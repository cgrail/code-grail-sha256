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
    public static let user = "admin"
    /// The password of `user` in the images of Cirrus Labs.
    static let password = "admin"
    public static let namePrefix = "cg-"
    /// Installs Tart with Homebrew, in a terminal on the Mac.
    public static let installCommand = "brew trust openai/tools; brew install openai/tools/tart"
    public static let website = URL(string: "https://tart.run")!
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
        let paths = target.mounts
        return paths.enumerated().map { ("folder\($0.offset)", $0.element) }
    }

    /// `hostOnly` gives the VM the host-only network: it reaches only the Mac, and the proxy of the app.
    static func runArguments(for target: EditorTarget, tokenFolder: String, hostOnly: Bool) -> [String] {
        ["run", name(for: target), "--no-graphics", "--dir=\(tokenShare):\(tokenFolder):ro"]
            + shares(for: target).map { "--dir=\($0.name):\($0.path)" } + (hostOnly ? ["--net-host"] : [])
    }

    /// The address of the Mac on the network of the VM: the first address of its subnet.
    /// shortcut: assumes the /24 network of vmnet, where the Mac has `.1`. Read the route of the VM if this breaks.
    public static func hostAddress(vmIP: String) -> String? {
        let parts = vmIP.split(separator: ".")
        guard parts.count == 4, parts.allSatisfy({ UInt8($0) != nil }) else { return nil }
        return parts.prefix(3).joined(separator: ".") + ".1"
    }

    /// The hosts that the proxy allows for a VM of the project, or `nil` for all hosts when the environment
    /// or the settings turn the firewall off. Like a container, plus the VS Code CLI and GitHub.
    public static func allowedHosts(settings: AppSettings) -> [String]? {
        guard settings.firewallEnabled else { return nil }
        let base = ImageFiles.allowedHosts.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty && !$0.hasPrefix("#") }
        return base + ["code.visualstudio.com", GitHubProjects.host] + settings.extraAllowedHosts
    }

    /// Sets the proxy for the system and for the shells of the VM, or removes it when `proxy` is `nil`.
    static func proxyLines(_ proxy: (host: String, port: UInt16)?) -> [String] {
        let q = TerminalCommand.quoted
        let services = "networksetup -listallnetworkservices | tail -n +2 | grep -v '^\\*' | while IFS= read -r s; do "
        guard let proxy else {
            return ["sudo rm -f \(proxyFile)",
                    services + #"sudo networksetup -setwebproxystate "$s" off; sudo networksetup -setsecurewebproxystate "$s" off; done"#]
        }
        let url = "http://\(proxy.host):\(proxy.port)"
        let exports = "export http_proxy=\(url) https_proxy=\(url) HTTP_PROXY=\(url) HTTPS_PROXY=\(url) "
            + "no_proxy=localhost,127.0.0.1 NO_PROXY=localhost,127.0.0.1"
        let source = "[ -f \(proxyFile) ] && . \(proxyFile)"
        return ["echo \(q(exports)) | sudo tee \(proxyFile) > /dev/null",
                // Each zsh reads /etc/zshenv, also the terminal of the app.
                "grep -q \(proxyFile) /etc/zshenv 2> /dev/null || echo \(q(source)) | sudo tee -a /etc/zshenv > /dev/null",
                services + #"sudo networksetup -setwebproxy "$s" \#(proxy.host) \#(proxy.port); sudo networksetup -setsecurewebproxy "$s" \#(proxy.host) \#(proxy.port); done"#]
    }

    static let proxyFile = "/etc/code-grail-proxy.sh"

    /// Links each shared folder to its path on the Mac, so that git finds the `.git` folder of a worktree.
    /// Then starts VS Code as `admin`. The first start downloads the VS Code CLI.
    /// `editorSettings` are the machine settings of VS Code from the app.
    static func setupScript(for target: EditorTarget, proxy: (host: String, port: UInt16)? = nil,
                            editorSettings: [String: Any] = [:]) -> String {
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
        lines += proxyLines(proxy)
        let settings = EditorAttention.vmSettingsFolder
        lines.append("sudo mkdir -p \(q(settings)) && printf '%s' \(q(EditorAttention.managedSettings)) | sudo tee \(q(settings + "/managed-settings.json")) > /dev/null")
        // Each interactive zsh reads /etc/zshrc, also the terminal of the app. The echo of macOS would change the backslashes.
        // The report is one line. A VM of an older version has an old line, so the new line replaces it.
        lines.append("sudo sed -i '' '/__grail_precmd/d' /etc/zshrc 2> /dev/null; printf '%s\\n' \(q(TerminalCommand.zshCommandReport)) | sudo tee -a /etc/zshrc > /dev/null")
        // No line of the script has the text `.code-grail/`, so that `pkill` does not end the script itself.
        let editor = [
            "[ -f \(proxyFile) ] && . \(proxyFile)",
            #"C="$HOME/.code-grail"; mkdir -p "$C/server/data/Machine""#,
            // shortcut: the file of the app replaces other machine settings in the VM. Merge them if a user needs own ones.
            "printf '%s' " + q(EditorSettings.json(editorSettings.filter { !($0.value is NSNull) }))
                + #" > "$C/server/data/Machine/settings.json""#,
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

    /// Clones the VM from `image` when it is missing and starts it when it does not run. `hostOnly` gives it the host-only network.
    /// The images of Cirrus Labs have the Tart guest agent and the user `admin` with sudo.
    /// The output of the VM goes to `logPath`. Returns the IP address of the VM.
    public func boot(_ target: EditorTarget, image: VMImage = .standard, cpus: Int, memoryGB: Int, hostOnly: Bool,
                     tokenFolder: String = tokenFolder.path,
                     logPath: String, report: @escaping StartReport = { _ in }) async throws -> String {
        let name = Self.name(for: target)
        report(.step(.services))
        let vm = try await list().first { $0.name == name }
        if vm == nil {
            report(.step(.image))
            try await runLogged(["clone", image.reference, name], report: report)
            // The download takes minutes, and the user can stop the start in this time.
            try Task.checkCancellation()
        }
        if vm?.running != true {
            report(.step(.container))
            try await runLogged(["set", name, "--cpu", String(cpus), "--memory", String(memoryGB * 1024)], report: report)
            // The VM runs as long as `tart run` runs, also after the shell ends.
            let run = TerminalCommand.line([Self.tool] + Self.runArguments(for: target, tokenFolder: tokenFolder, hostOnly: hostOnly))
                + " >> " + TerminalCommand.quoted(logPath) + " 2>&1 < /dev/null &"
            report(.output("$ " + run + "\n"))
            try await check(runner.run("/bin/sh", ["-c", run]), ["run"])
        }
        return try await runLogged(["ip", "--wait", "300", name], report: report)
            .output.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Links the folders, sets the proxy of the VM or removes it, and starts VS Code in the VM.
    public func startEditor(_ target: EditorTarget, proxy: (host: String, port: UInt16)?, editorSettings: [String: Any] = [:],
                            report: @escaping StartReport = { _ in }) async throws {
        report(.step(.editor))
        let script = Self.setupScript(for: target, proxy: proxy, editorSettings: editorSettings)
        try await runLogged(["exec", Self.name(for: target), "/bin/sh", "-c", script], report: report)
    }

    /// The IP address of the running VM, or `nil` when it has none.
    public func ip(name: String) async -> String? {
        guard let result = try? await runner.run(Self.tool, ["ip", name]), result.succeeded else { return nil }
        let ip = result.output.trimmingCharacters(in: .whitespacesAndNewlines)
        return ip.isEmpty ? nil : ip
    }

    /// Opens the screen of the VM in Screen Sharing. The images of Cirrus Labs have Screen Sharing on.
    public static func screenURL(ip: String) -> URL? {
        URL(string: "vnc://\(user):\(password)@\(ip)")
    }

    public func isRunning(_ name: String) async -> Bool {
        (try? await list().first { $0.name == name }?.running) ?? false
    }

    public func stop(name: String) async {
        _ = try? await runner.run(Self.tool, ["stop", name, "--timeout", "10"])
    }

    /// Stops the VMs of `names` and deletes them with their disks. A VM that does not exist is no error.
    public func delete(names: [String]) async {
        let existing = Set(((try? await list()) ?? []).map(\.name))
        for name in names where existing.contains(name) {
            await stop(name: name)
            _ = try? await runner.run(Self.tool, ["delete", name])
        }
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
    func check(_ result: CommandResult, _ words: [String]) throws -> CommandResult {
        guard result.succeeded else { throw CommandError(command: ([Self.tool] + words).joined(separator: " "), result: result) }
        return result
    }
}
