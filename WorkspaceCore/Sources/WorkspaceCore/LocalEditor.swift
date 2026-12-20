import Foundation

/// VS Code on the Mac for the folders that run without a container.
/// One `code serve-web` of the VS Code app serves all these folders, behind the editor proxy.
public enum LocalEditor {
    /// The first path segment of the editor pages, like the name of a container.
    public static let routeName = "local"
    public static let bundleID = "com.microsoft.VSCode"

    /// The command-line tool in the VS Code app that has `serve-web`.
    public static func cliPath(appPath: String) -> String {
        appPath + "/Contents/Resources/app/bin/code-tunnel"
    }

    /// The arguments of `code-tunnel`. The token is in a file, so that other programs cannot read it in the process list.
    /// The server keeps the folder trust of VS Code: without a container, a folder must not run code before you trust it.
    public static func serveArguments(port: Int, tokenFile: String, dataPath: String) -> [String] {
        ["serve-web", "--host", "127.0.0.1", "--port", String(port),
         "--connection-token-file", tokenFile, "--accept-server-license-terms",
         "--server-base-path", "/" + routeName, "--server-data-dir", dataPath]
    }

    /// The keys of the app for VS Code, like in the container: the files in the keys folder.
    /// `zip -q -r -X code-grail-keys.vsix extension` in that folder makes the extension that the preload installs.
    public static let keysFiles = ["install-keys.js": ImageFiles.installKeys, "extension/package.json": ImageFiles.keysExtension]

    /// `NODE_OPTIONS` of the server: the preload of `keysFolder`. The quotes keep the spaces of the path.
    public static func nodeOptions(keysFolder: String) -> String {
        "--require \"\(keysFolder)/install-keys.js\""
    }

    /// Ends all processes whose command line has `folder`: the CLI and the VS Code server that it starts.
    /// A SIGINT to the CLI alone leaves the server running. At the start of the app, this also ends what a crash left.
    public static func stopAll(folder: String, runner: CommandRunner) async {
        // pkill gives the status 1 when no process matches.
        _ = try? await runner.run("pkill", ["-f", NSRegularExpression.escapedPattern(for: folder)])
    }

    /// The machine settings of the server from `old`, the JSON of the file: `aiFeatures` false turns off
    /// the chat and the AI features of VS Code, like `machine-settings.js` in the container.
    /// `nil` when `old` is not plain JSON: the file then stays as it is.
    public static func machineSettings(old: Data?, aiFeatures: Bool) -> Data? {
        var settings: [String: Any] = [:]
        if let old {
            guard let parsed = try? JSONSerialization.jsonObject(with: old) as? [String: Any] else { return nil }
            settings = parsed
        }
        settings["chat.disableAIFeatures"] = aiFeatures ? nil : true
        return try? JSONSerialization.data(withJSONObject: settings, options: [.prettyPrinted, .sortedKeys])
    }
}
