import AppKit
import WorkspaceCore

/// The one `code serve-web` on the Mac for the folders without a container. It runs while one of them is open.
@MainActor
final class LocalEditorServer {
    private var process: Process?
    private var port: Int?
    /// Gets the output of the server while it runs. Set it before the start.
    var onOutput: @Sendable (String) -> Void = { _ in }

    var isRunning: Bool { process?.isRunning == true }

    /// The token file, the server data and the CLI data, in `~/Library/Application Support/CodeGrail/local-editor`.
    nonisolated private static let folder = AppFolders.applicationSupport.appendingPathComponent("local-editor")
    /// The workspace storage of the server: a folder for each window, with the lock of its extension host.
    nonisolated static var workspaceStoragePath: String {
        folder.appendingPathComponent("server/data/User/workspaceStorage").path
    }

    /// Starts the server unless it runs, and returns its port.
    func start(token: String, aiFeatures: Bool) throws -> Int {
        if let port, isRunning { return port }
        guard let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: LocalEditor.bundleID) else {
            throw CocoaError(.fileNoSuchFile, userInfo: [NSLocalizedDescriptionKey:
                "VS Code is not installed. Install VS Code on the Mac to open a folder without a container."])
        }
        guard let port = EditorSupport.freePort() else {
            throw CocoaError(.featureUnsupported, userInfo: [NSLocalizedDescriptionKey: "No free port found."])
        }
        let server = Self.folder.appendingPathComponent("server")
        let tokenFile = Self.folder.appendingPathComponent("token")
        let machine = server.appendingPathComponent("data/Machine")
        try FileManager.default.createDirectory(at: machine, withIntermediateDirectories: true)
        guard FileManager.default.createFile(atPath: tokenFile.path, contents: Data(token.utf8),
                                             attributes: [.posixPermissions: 0o600]) else {
            throw CocoaError(.fileWriteUnknown, userInfo: [NSLocalizedDescriptionKey: "The app cannot write \(tokenFile.path)."])
        }
        let settingsFile = machine.appendingPathComponent("settings.json")
        if let settings = LocalEditor.machineSettings(old: try? Data(contentsOf: settingsFile), aiFeatures: aiFeatures) {
            try settings.write(to: settingsFile)
        }

        let keys = Self.folder.appendingPathComponent("keys")
        try Self.writeKeys(to: keys)

        let process = Process()
        process.executableURL = URL(fileURLWithPath: LocalEditor.cliPath(appPath: app.path))
        process.arguments = LocalEditor.serveArguments(port: port, tokenFile: tokenFile.path, dataPath: server.path)
        var environment = ProcessInfo.processInfo.environment
        environment["PATH"] = HostSearchPath.value
        environment["VSCODE_CLI_DATA_DIR"] = Self.folder.appendingPathComponent("cli").path
        environment["NODE_OPTIONS"] = LocalEditor.nodeOptions(keysFolder: keys.path)
        process.environment = environment
        process.currentDirectoryURL = FileManager.default.homeDirectoryForCurrentUser
        process.standardInput = FileHandle.nullDevice
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        let onOutput = onOutput
        pipe.fileHandleForReading.readabilityHandler = { handle in
            let data = handle.availableData
            if data.isEmpty {
                handle.readabilityHandler = nil
            } else {
                onOutput(String(decoding: data, as: UTF8.self))
            }
        }
        try process.run()
        self.process = process
        self.port = port
        return port
    }

    /// Writes the preload and the extension with the keys of the app, like the image has them.
    private static func writeKeys(to folder: URL) throws {
        for (name, content) in LocalEditor.keysFiles {
            let file = folder.appendingPathComponent(name)
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(content.utf8).write(to: file)
        }
        let vsix = folder.appendingPathComponent("code-grail-keys.vsix")
        try? FileManager.default.removeItem(at: vsix)
        let zip = Process()
        zip.executableURL = URL(fileURLWithPath: "/usr/bin/zip")
        zip.arguments = ["-q", "-r", "-X", vsix.lastPathComponent, "extension"]
        zip.currentDirectoryURL = folder
        try zip.run()
        zip.waitUntilExit()
    }

    /// Ends the CLI and the VS Code server that it started, also when a crash of the app left them.
    func stop() async {
        process?.interrupt()
        process = nil
        port = nil
        await LocalEditor.stopAll(folder: Self.folder.path, runner: ProcessRunner())
    }
}
