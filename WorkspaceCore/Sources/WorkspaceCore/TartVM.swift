import Foundation

public enum TartError: Error, Equatable, LocalizedError {
    case notInstalled

    public var errorDescription: String? {
        "Tart is not installed. Install it with: brew install openai/tools/tart"
    }
}

/// A macOS VM of Tart for each folder of a project that runs in a VM, for example for Xcode builds.
/// The VM gets the folder, at the same path as on the Mac, and runs `code serve-web` of VS Code.
public struct TartVM: Sendable {
    public static let tool = "tart"
    /// A macOS image of Cirrus Labs with Xcode, the Tart guest agent, and the user `admin` with sudo.
    public static let image = "ghcr.io/cirruslabs/macos-tahoe-xcode:latest"
    public static let user = "admin"
    public static let namePrefix = "cg-"
    public static let editorPort = 8000
    /// The folder on the Mac with the editor token, which each VM reads. It holds nothing else.
    public static var tokenFolder: URL { AppFolders.applicationSupport.appendingPathComponent("vm-token") }
    /// A macOS guest mounts the shared folders of Tart here.
    static let sharesPath = "/Volumes/My Shared Files"
    static let tokenShare = "grail"

    let runner: CommandRunner

    public init(runner: CommandRunner) {
        self.runner = runner
    }

    /// A stable VM name for the target, for example `cg-project1-main-3f9a01`. It is also the route of the proxy.
    public static func name(for target: EditorTarget) -> String {
        namePrefix + ContainerSpec.containerName(for: target).dropFirst(ContainerSpec.namePrefix.count)
    }

    public static func isVM(_ name: String) -> Bool { name.hasPrefix(namePrefix) }

    /// The shared folders of the VM by share name: the folder, and for a worktree the `.git` folder of its project.
    static func shares(for target: EditorTarget) -> [(name: String, path: String)] {
        let paths = target.kind == .worktree ? [target.path, target.gitDirectoryPath] : [target.path]
        return paths.enumerated().map { ("folder\($0.offset)", $0.element) }
    }

    static func runArguments(for target: EditorTarget, tokenFolder: String) -> [String] {
        ["run", name(for: target), "--no-graphics", "--dir=\(tokenShare):\(tokenFolder):ro"]
            + shares(for: target).map { "--dir=\($0.name):\($0.path)" }
    }

    /// Links each shared folder to its path on the Mac, so that git finds the `.git` folder of a worktree.
    /// Then starts VS Code as `admin`. The first start downloads the VS Code CLI.
    static func setupScript(for target: EditorTarget) -> String {
        let name = name(for: target)
        let q = TerminalCommand.quoted
        var lines = ["set -e",
                     // The guest mounts the shares some seconds after the boot.
                     "i=0; while [ ! -d \(q(sharesPath + "/" + tokenShare)) ] && [ $i -lt 120 ]; do sleep 1; i=$((i+1)); done"]
        for share in shares(for: target) {
            let parent = (share.path as NSString).deletingLastPathComponent
            // shortcut: a real folder at this path in the guest stays, so the link does not replace it.
            lines.append("sudo mkdir -p \(q(parent)) && sudo rm -f \(q(share.path)) && sudo ln -s \(q(sharesPath + "/" + share.name)) \(q(share.path))")
        }
        // No line of the script has the text `.code-grail/`, so that `pkill` does not end the script itself.
        let editor = [
            #"C="$HOME/.code-grail"; mkdir -p "$C""#,
            #"[ -x "$C/code" ] || { curl -fsSL 'https://code.visualstudio.com/sha/download?build=stable&os=cli-darwin-arm64' -o /tmp/vscode-cli.zip && ditto -x -k /tmp/vscode-cli.zip "$C"; }"#,
            // A VM that ran before has a server with an old token.
            "pkill -f '[.]code-grail/' || true",
            #"VSCODE_CLI_DATA_DIR="$C/cli" nohup "$C/code" "#
                + TerminalCommand.line(["serve-web", "--host", "0.0.0.0", "--port", String(editorPort),
                                        "--connection-token-file", sharesPath + "/" + tokenShare + "/token",
                                        "--accept-server-license-terms", "--server-base-path", "/" + name])
                + #" --server-data-dir "$C/server" > "$C/serve-web.log" 2>&1 < /dev/null &"#,
        ].joined(separator: "\n")
        lines.append(TerminalCommand.line(["sudo", "-u", user, "-H", "/bin/sh", "-c", editor]))
        return lines.joined(separator: "\n")
    }

    /// Writes the editor token for the VMs in a file that only the user can read.
    public static func writeToken(_ token: String, folder: URL = tokenFolder) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let file = folder.appendingPathComponent("token")
        guard FileManager.default.createFile(atPath: file.path, contents: Data(token.utf8), attributes: [.posixPermissions: 0o600]) else {
            throw CocoaError(.fileWriteUnknown, userInfo: [NSLocalizedDescriptionKey: "The app cannot write \(file.path)."])
        }
    }

    /// Clones the VM when it is missing, starts it when it does not run, and starts VS Code in it.
    /// The output of the VM goes to `logPath`. Returns the IP address of the VM.
    public func start(_ target: EditorTarget, cpus: Int, memoryGB: Int, tokenFolder: String = tokenFolder.path,
                      logPath: String, report: @escaping StartReport = { _ in }) async throws -> String {
        let name = Self.name(for: target)
        report(.step(.services))
        let vm = try await list().first { $0.name == name }
        if vm == nil {
            report(.step(.image))
            try await runLogged(["clone", Self.image, name], report: report)
        }
        if vm?.running != true {
            report(.step(.container))
            try await runLogged(["set", name, "--cpu", String(cpus), "--memory", String(memoryGB * 1024)], report: report)
            // The VM runs as long as `tart run` runs, also after the shell ends.
            let run = TerminalCommand.line([Self.tool] + Self.runArguments(for: target, tokenFolder: tokenFolder))
                + " >> " + TerminalCommand.quoted(logPath) + " 2>&1 < /dev/null &"
            report(.output("$ " + run + "\n"))
            try await check(runner.run("/bin/sh", ["-c", run]), ["run"])
        }
        let ip = try await runLogged(["ip", "--wait", "300", name], report: report)
            .output.trimmingCharacters(in: .whitespacesAndNewlines)
        report(.step(.editor))
        try await runLogged(["exec", name, "/bin/sh", "-c", Self.setupScript(for: target)], report: report)
        return ip
    }

    public func isRunning(_ name: String) async -> Bool {
        (try? await list().first { $0.name == name }?.running) ?? false
    }

    public func stop(name: String) async {
        _ = try? await runner.run(Self.tool, ["stop", name, "--timeout", "10"])
    }

    /// Stops all VMs of the app, also the ones that a crash of the app left.
    public func stopAll() async {
        let names = ((try? await list()) ?? []).filter { Self.isVM($0.name) && $0.running }.map(\.name)
        await withTaskGroup(of: Void.self) { group in
            for name in names { group.addTask { await stop(name: name) } }
        }
    }

    /// The local VMs of Tart.
    func list() async throws -> [(name: String, running: Bool)] {
        let result = try await runner.run(Self.tool, ["list", "--source", "local", "--format", "json"])
        // `env` gives 127 when it cannot find the tool.
        if result.status == 127 { throw TartError.notInstalled }
        try check(result, ["list"])
        struct Entry: Decodable { let Name: String; let Running: Bool }
        return try JSONDecoder().decode([Entry].self, from: Data(result.output.utf8)).map { ($0.Name, $0.Running) }
    }

    @discardableResult
    private func runLogged(_ arguments: [String], report: @escaping StartReport) async throws -> CommandResult {
        report(.output("$ " + ([Self.tool] + arguments.prefix(3)).joined(separator: " ") + "\n"))
        return try check(await runner.run(Self.tool, arguments) { report(.output($0)) }, Array(arguments.prefix(1)))
    }

    @discardableResult
    private func check(_ result: CommandResult, _ words: [String]) throws -> CommandResult {
        guard result.succeeded else { throw CommandError(command: ([Self.tool] + words).joined(separator: " "), result: result) }
        return result
    }
}
