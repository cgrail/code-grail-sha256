import Foundation

/// Opens a file in a running VS Code page without a new load of the page. The command line interface of VS Code
/// sends the file to the window through a socket of its extension host, like `code file` in its terminal.
public enum EditorOpen {
    /// Opens `file` in the VS Code page `editorURL` that runs in `container`.
    /// The newest socket belongs to the window that loaded last: the web view of the app.
    public static func inContainer(_ file: String, editorURL: URL, container: String, runner: CommandRunner) async throws {
        let json = try request(file, editorURL: editorURL)
        _ = try await runner.runChecked(ContainerManager.tool, ["exec", "--user", "dev", container, "sh", "-c", containerScript, "sh", json])
    }

    static let containerScript = #"sock=$(ls -t /tmp/vscode-ipc-*.sock 2>/dev/null | head -n 1); [ -n "$sock" ] || exit 3; "#
        + #"exec curl -sf --max-time 5 --unix-socket "$sock" -H 'content-type: application/json' --data "$1" http://localhost/"#

    /// Opens `file` in the VS Code page `editorURL` of `LocalEditor`, on the Mac. One server has the windows of all these
    /// folders, so the socket must belong to the window of the folder:
    /// the lock file in the workspace storage of the folder has the process of its extension host, and `netstat` has its socket.
    /// - Parameter storagePath: the `User/workspaceStorage` folder of the server data.
    public static func onMac(_ file: String, editorURL: URL, storagePath: String, runner: CommandRunner) async throws {
        let json = try request(file, editorURL: editorURL)
        guard let folderURI = folderURI(editorURL) else { throw CocoaError(.fileNoSuchFile) }
        let pids = lockProcesses(workspace: workspaceID(folderURI), storagePath: storagePath)
        let netstat = try await runner.runChecked("netstat", ["-anv", "-f", "unix"]).output
        // An extension host from before a new load of the page can still run. The newest socket is of the window that shows.
        let date = { (path: String) in
            (try? FileManager.default.attributesOfItem(atPath: path)[.modificationDate] as? Date) ?? .distantPast
        }
        guard let socket = sockets(of: pids, netstat: netstat).max(by: { date($0) < date($1) }) else {
            throw CocoaError(.fileNoSuchFile)
        }
        _ = try await runner.runChecked("curl", ["-sf", "--max-time", "5", "--unix-socket", socket,
                                                 "-H", "content-type: application/json", "--data", json, "http://localhost/"])
    }

    /// The `open` request of the command line interface. `forceReuseWindow` opens the file in the window, not in a new one.
    static func request(_ file: String, editorURL: URL) throws -> String {
        guard let uri = QuickOpen.fileURI(editorURL, file: file) else { throw CocoaError(.fileNoSuchFile) }
        let request: [String: Any] = ["type": "open", "fileURIs": [uri], "forceReuseWindow": true]
        return String(decoding: try JSONSerialization.data(withJSONObject: request), as: UTF8.self)
    }

    /// The folder of the page as VS Code writes it, like `vscode-remote://127.0.0.1:47800/Users/me/a%20b`.
    static func folderURI(_ editorURL: URL) -> String? {
        guard let components = URLComponents(url: editorURL, resolvingAgainstBaseURL: false),
              let folder = components.queryItems?.first(where: { $0.name == "folder" })?.value,
              let host = components.host, let port = components.port else { return nil }
        // VS Code encodes all characters of a path except the unreserved ones and "/".
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~/")
        guard let path = folder.addingPercentEncoding(withAllowedCharacters: allowed) else { return nil }
        return "vscode-remote://\(host):\(port)" + path
    }

    /// The name of the workspace storage folder of `folderURI`: the string hash of VS Code, in hex.
    static func workspaceID(_ folderURI: String) -> String {
        func mix(_ value: Int32, _ hash: Int32) -> Int32 { ((hash << 5) &- hash) &+ value }
        let hash = folderURI.utf16.reduce(mix(149_417, 0)) { mix(Int32($1), $0) }
        return hash < 0 ? "-" + String(-Int64(hash), radix: 16) : String(hash, radix: 16)
    }

    /// The processes in the lock files of the workspace storage of `workspace`. A second window of the same folder
    /// gets the folder `<workspace>-1`, and so on.
    static func lockProcesses(workspace: String, storagePath: String) -> Set<Int32> {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: storagePath)) ?? []
        return Set(names.filter { $0 == workspace || ($0.hasPrefix(workspace + "-") && Int($0.dropFirst(workspace.count + 1)) != nil) }
            .compactMap { name -> Int32? in
                let lock = (storagePath as NSString).appendingPathComponent(name + "/vscode.lock")
                guard let data = FileManager.default.contents(atPath: lock),
                      let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
                return (json["pid"] as? NSNumber).map { $0.int32Value }
            })
    }

    /// The command line sockets of `pids` in the output of `netstat -anv -f unix`, which ends each line with the process and the path.
    static func sockets(of pids: Set<Int32>, netstat: String) -> [String] {
        netstat.split(separator: "\n").compactMap { line in
            guard let match = line.firstMatch(of: #/\bnode:(\d+)\s.*\s(/\S*/vscode-ipc-[^/\s]+\.sock)$/#),
                  let pid = Int32(match.1), pids.contains(pid) else { return nil }
            return String(match.2)
        }
    }
}
