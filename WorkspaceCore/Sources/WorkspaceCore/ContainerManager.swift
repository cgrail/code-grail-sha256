import Foundation

public enum ContainerManagerError: Error, Equatable, LocalizedError {
    case notInstalled

    public var errorDescription: String? {
        switch self {
        case .notInstalled:
            return "Apple's container tool is not installed. Install the signed package from "
                + ContainerManager.downloadURL.absoluteString + ", then try again."
        }
    }
}

/// The result of the wait for the editor.
public enum EditorWait: Equatable, Sendable {
    case reachable
    /// The container stopped, for example because the firewall setup failed.
    case stopped
    case timedOut
}

extension EditorWait {
    /// Tells if an answer of the editor address is the editor. While `code serve-web` downloads
    /// the VS Code server, it answers with status 200 and a short page that only says so.
    public static func isEditorPage(status: Int, body: String) -> Bool {
        status < 500 && !body.contains("Code Server is downloading")
    }
}

/// Controls editor containers with the `container` tool of Apple.
public actor ContainerManager {
    public static let tool = "container"
    /// The releases page with the signed installer package of the `container` tool.
    public static let downloadURL = URL(string: "https://github.com/apple/container/releases")!

    let runner: CommandRunner
    let buildFolder: URL
    private let sharedFolders: SharedFolders
    /// The first preparation for each image. Later editors with the image wait for it and do not build the image again.
    private var preparations: [ContainerImage: Task<Void, Error>] = [:]
    private var prepared: Set<ContainerImage> = []
    /// The newest preparation. The next one waits for it, because all of them create the shared folders.
    private var lastPreparation: Task<Void, Error>?

    public init(runner: CommandRunner,
                buildFolder: URL = FileManager.default.temporaryDirectory.appendingPathComponent("code-grail-image"),
                sharedFolders: SharedFolders = .standard) {
        self.runner = runner
        self.buildFolder = buildFolder
        self.sharedFolders = sharedFolders
    }

    /// Starts the container system, builds the image when it is missing and creates the shared folders.
    /// - Parameters:
    ///   - image: the image of the container.
    ///   - userID: the uid of the Mac user. The `dev` user in the container gets the same uid.
    ///   - report: gets the steps and the command output.
    public func prepare(_ image: ContainerImage = .standard, userID: UInt32, report: @escaping StartReport = { _ in }) async throws {
        report(.step(.services))
        if let preparation = preparations[image] {
            if !prepared.contains(image) {
                report(.output("Another editor prepares the container services and the image. This editor waits for it.\n"))
            }
            try await preparation.value
            return
        }
        let task = Task { [lastPreparation] in
            _ = await lastPreparation?.result
            try await self.runPreparation(image, userID: userID, report: report)
        }
        preparations[image] = task
        lastPreparation = task
        do {
            try await task.value
            prepared.insert(image)
        } catch {
            preparations[image] = nil
            throw error
        }
    }

    /// The next start with one of the images looks for the image again.
    func forgetPreparations(of tags: [String]) {
        preparations = preparations.filter { !tags.contains($0.key.tag) }
        prepared = prepared.filter { !tags.contains($0.tag) }
    }

    /// Starts the editor container for the spec. A container with the same name is removed first.
    public func start(_ spec: ContainerSpec, report: @escaping StartReport = { _ in }) async throws {
        report(.step(.container))
        let servers = sharedFolders.path(of: SharedFolders.vscodeCLI) + "/serve-web"
        for name in ServerCache.removeBroken(in: servers) {
            report(.output("Removed the VS Code server \(name), because its download did not end. The editor downloads it again.\n"))
        }
        _ = try await runner.run(Self.tool, ["delete", "--force", spec.containerName])
        try await createVolumeIfMissing(ContainerSpec.dataVolumeName(for: spec.target))
        report(.output("$ " + ([Self.tool] + spec.loggedRunArguments).joined(separator: " ") + "\n"))
        let result = try await runner.run(Self.tool, spec.runArguments) { report(.output($0)) }
        try check(result, ["run"])
    }

    /// Waits until the editor answers. Every second try it checks the container and gives its output to `report`.
    /// - Parameters:
    ///   - timeout: the first start downloads the VS Code server, so the default is 5 minutes.
    ///   - isReachable: tells if the editor answers at the address.
    public func waitForEditor(_ spec: ContainerSpec, timeout: TimeInterval = 300, interval: TimeInterval = 1,
                              isReachable: @Sendable (URL) async -> Bool,
                              report: @escaping StartReport = { _ in }) async -> EditorWait {
        report(.step(.editor))
        let deadline = Date().addingTimeInterval(timeout)
        var attempt = 0
        while true {
            if await isReachable(spec.editorURL) { return .reachable }
            if attempt % 2 == 0 {
                let state = await state(containerName: spec.containerName)
                guard state == .running else {
                    report(.containerOutput(await stopOutput(containerName: spec.containerName, state: state)))
                    return .stopped
                }
                if let output = await lastLines(["logs", spec.containerName]) {
                    report(.containerOutput(output))
                }
            }
            attempt += 1
            if Date() >= deadline || Task.isCancelled { return .timedOut }
            try? await Task.sleep(nanoseconds: UInt64(interval * 1_000_000_000))
        }
    }

    /// Stops the container, so that the editor can save its state, then removes it.
    /// The app does not start containers with `--rm`, because the output of a container
    /// that stopped by itself must stay readable.
    public func stop(containerName: String) async {
        // The editor ends at once on SIGINT. It ignores SIGTERM, so the default stop waits 5 seconds.
        _ = try? await runner.run(Self.tool, ["stop", "--signal", "SIGINT", containerName])
        _ = try? await runner.run(Self.tool, ["delete", "--force", containerName])
    }

    /// Deletes the data volume of the container of `target`. The container must not run. A missing volume is no error.
    public func deleteData(of target: EditorTarget) async throws {
        let name = ContainerSpec.dataVolumeName(for: target)
        guard try await volumeExists(name) else { return }
        try await runner.runChecked(Self.tool, ["volume", "delete", name])
    }

    /// Stops and removes all editor containers of this app, also those from an earlier app session.
    public func stopAll() async {
        guard let result = try? await runner.run(Self.tool, ["list", "--all", "--format", "json"]),
              result.succeeded else {
            return
        }
        await withTaskGroup(of: Void.self) { group in
            for name in Self.editorContainerNames(inListOutput: result.output) {
                group.addTask { await self.stop(containerName: name) }
            }
        }
    }

    /// The run state of the container. When the tool cannot run, the state counts as running.
    private func state(containerName: String) async -> ContainerRunState {
        guard let result = try? await runner.run(Self.tool, ["inspect", containerName]) else { return .running }
        guard result.succeeded else { return .missing }
        return ContainerRunState.parse(inspectOutput: result.output)
    }

    /// The output and the boot log of a container that stopped, to show why it stopped.
    private func stopOutput(containerName: String, state: ContainerRunState) async -> String {
        guard state == .stopped else { return "The container is gone. The app could not read its output." }
        let output = await lastLines(["logs", containerName]) ?? ""
        var text = output.isEmpty ? "The container wrote no output." : output
        if let boot = await lastLines(["logs", "--boot", containerName]), !boot.isEmpty {
            text += "\n\nBoot log of the container:\n" + boot
        }
        return text
    }

    /// All output of the container, with the lines of the network log. `nil` when it fails.
    /// shortcut: reads the whole output each time; read only new lines if long sessions get slow.
    public func output(containerName: String) async -> String? {
        guard let result = try? await runner.run(Self.tool, ["logs", containerName]), result.succeeded else { return nil }
        return result.output + result.errorOutput
    }

    /// The last 30 lines that the command writes, without the network log, or `nil` when it fails.
    private func lastLines(_ arguments: [String]) async -> String? {
        guard let result = try? await runner.run(Self.tool, arguments), result.succeeded else { return nil }
        let lines = (result.output + result.errorOutput).split(separator: "\n")
            .filter { !$0.contains(NetworkLog.marker) }.suffix(30)
        return lines.joined(separator: "\n")
    }

    /// Reads the git user name and email of the Mac user. Returns `nil` when one is missing.
    public func gitIdentity() async -> GitIdentity? {
        guard let name = try? await runner.run("git", ["config", "--global", "user.name"]),
              let email = try? await runner.run("git", ["config", "--global", "user.email"]),
              name.succeeded, email.succeeded else { return nil }
        let trimmedName = name.output.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedEmail = email.output.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty, !trimmedEmail.isEmpty else { return nil }
        return GitIdentity(name: trimmedName, email: trimmedEmail)
    }

    /// Finds the names of editor containers in the JSON output of `container list`.
    static func editorContainerNames(inListOutput output: String) -> [String] {
        let pattern = #""id"\s*:\s*"(ww-[a-z0-9-]+)""#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let range = NSRange(output.startIndex..., in: output)
        var names: [String] = []
        for match in regex.matches(in: output, range: range) {
            guard let nameRange = Range(match.range(at: 1), in: output) else { continue }
            let name = String(output[nameRange])
            if !name.hasSuffix("-data") && !names.contains(name) {
                names.append(name)
            }
        }
        return names
    }

    private func runPreparation(_ image: ContainerImage, userID: UInt32, report: @escaping StartReport) async throws {
        try await startSystem(report: report)
        if try await !exists(image) {
            report(.step(.image))
            try await build(image, userID: userID, report: report)
        }
        try await createSharedFolders(image, report: report)
    }

    /// Creates the shared folders that are missing. A new folder gets the content of the named volume
    /// of app version 0.2, so that the Claude Code sign-in and history stay. The volumes stay as they are.
    private func createSharedFolders(_ image: ContainerImage, report: @escaping StartReport) async throws {
        let fileManager = FileManager.default
        let missing = SharedFolders.all.filter { !fileManager.fileExists(atPath: sharedFolders.path(of: $0)) }
        guard !missing.isEmpty else { return }
        let volumes = try await runner.runChecked(Self.tool, ["volume", "list", "--format", "json"]).output
        let toCopy = missing.filter { volumes.contains("\"\($0.oldVolume)\"") }
        // A volume can be in only one running container: stop the editors of an earlier app session.
        if !toCopy.isEmpty { await stopAll() }
        for folder in missing {
            let path = sharedFolders.path(of: folder)
            // The folder gets its name only after the copy, so that a failed copy is done again next time.
            let partial = path + ".partial"
            try? fileManager.removeItem(atPath: partial)
            try fileManager.createDirectory(atPath: partial, withIntermediateDirectories: true)
            if toCopy.contains(folder) {
                let result = try await runLogged(["run", "--rm", "--entrypoint", "/bin/cp",
                                                  "--volume", "\(folder.oldVolume):/from", "--volume", "\(partial):/to",
                                                  // Not `-a`: a folder of the Mac refuses new owners and times.
                                                  image.tag, "-R", "/from/.", "/to/"],
                                                 report: report)
                try check(result, ["run"])
            }
            try fileManager.moveItem(atPath: partial, toPath: path)
        }
    }

    /// Starts the container services. The first start installs the default Linux kernel
    /// without a question, because the app has no terminal to answer it.
    func startSystem(report: @escaping StartReport) async throws {
        let result = try await runLogged(["system", "start", "--enable-kernel-install"], report: report)
        // `env` gives 127 when it cannot find the tool.
        if result.status == 127 { throw ContainerManagerError.notInstalled }
        try check(result, ["system", "start"])
    }

    /// Runs the command, writes it and its output to the log while it runs.
    func runLogged(_ arguments: [String], report: @escaping StartReport) async throws -> CommandResult {
        report(.output("$ " + ([Self.tool] + arguments).joined(separator: " ") + "\n"))
        return try await runner.run(Self.tool, arguments) { report(.output($0)) }
    }

    func check(_ result: CommandResult, _ commandWords: [String]) throws {
        guard result.succeeded else {
            throw CommandError(command: ([Self.tool] + commandWords).joined(separator: " "), result: result)
        }
    }

    private func createVolumeIfMissing(_ name: String) async throws {
        guard try await !volumeExists(name) else { return }
        try await runner.runChecked(Self.tool, ["volume", "create", name])
    }

    private func volumeExists(_ name: String) async throws -> Bool {
        try await runner.runChecked(Self.tool, ["volume", "list", "--format", "json"]).output.contains("\"\(name)\"")
    }
}
