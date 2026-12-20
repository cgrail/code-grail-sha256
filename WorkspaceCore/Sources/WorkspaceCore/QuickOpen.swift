import Foundation

/// One line of **Open Quickly**: a project, a folder, or a file of a folder.
public struct QuickOpenItem: Hashable, Identifiable, Sendable {
    public enum Kind: Int, Hashable, Sendable {
        case project, folder, file
    }

    public let kind: Kind
    /// The name that the filter looks at first: the project, the folder or the file name.
    public let title: String
    /// Where the item is, for example the folder and the folders of a file.
    public let detail: String
    /// The value of `AppModel.selectedPath` that selects the project or the folder.
    public let selection: String
    /// The path of a file in its folder, for example `Sources/App.swift`.
    public let file: String?

    public var id: String { selection + "\u{0}" + (file ?? "") }
}

/// Finds projects, folders and files of all projects, like the command palette of VS Code.
public enum QuickOpen {
    /// The most files of one folder. A folder with more is most likely full of data or dependencies.
    // shortcut: larger folders show only their first files; read them in pages if people ask.
    static let fileLimit = 20_000

    /// The projects and their folders.
    public static func items(of snapshot: WorkspaceSnapshot) -> [QuickOpenItem] {
        snapshot.projects.flatMap { project in
            [QuickOpenItem(kind: .project, title: project.name, detail: "Project", selection: WorkspaceSnapshot.selection(ofProject: project.path), file: nil)]
                + ([project.mainCheckout] + project.worktrees).map { QuickOpenItem(kind: .folder, title: $0.name, detail: $0.branch ?? project.name, selection: $0.path, file: nil) }
        }
    }

    /// The files of `target`: the files of git and the new files that git does not ignore.
    public static func files(of target: EditorTarget, runner: CommandRunner) async -> [QuickOpenItem] {
        let output = (try? await runner.runChecked("git", HostGit.arguments(in: target.path, [
            "ls-files", "-z", "--cached", "--others", "--exclude-standard"])).output) ?? ""
        return output.split(separator: "\0").prefix(fileLimit).map { file in
            let folder = (String(file) as NSString).deletingLastPathComponent
            return QuickOpenItem(kind: .file, title: (String(file) as NSString).lastPathComponent,
                                 detail: folder.isEmpty ? target.name : target.name + "/" + folder,
                                 selection: target.path, file: String(file))
        }
    }

    /// The items that match `query`, the best first. Without a query, only the projects and folders show.
    /// Each word of the query must match: in the title first, else in the detail and title together.
    public static func matches(_ items: [QuickOpenItem], query: String, limit: Int = 60) -> [QuickOpenItem] {
        let words = query.lowercased().split(separator: " ").map(String.init)
        guard !words.isEmpty else { return Array(items.filter { $0.kind != .file }.prefix(limit)) }
        let scored: [(item: QuickOpenItem, score: Int)] = items.compactMap { item in
            let title = item.title.lowercased()
            let full = (item.detail + "/" + item.title).lowercased()
            var total = 0
            for word in words {
                guard let score = score(word, title: title, full: full) else { return nil }
                total += score
            }
            return (item, total)
        }
        return scored.sorted {
            ($0.score, $0.item.kind.rawValue, $0.item.title.count) < ($1.score, $1.item.kind.rawValue, $1.item.title.count)
        }
        .prefix(limit).map(\.item)
    }

    /// 0 is the best: the title starts with the word. `nil` when the word does not match.
    static func score(_ word: String, title: String, full: String) -> Int? {
        if title.hasPrefix(word) { return 0 }
        if title.contains(word) { return 1 }
        if isSubsequence(word, of: title) { return 2 }
        if full.contains(word) { return 3 }
        if isSubsequence(word, of: full) { return 4 }
        return nil
    }

    /// `true` when the characters of `word` are in `text` in the same order, like "wch" in "WorkingChanges".
    static func isSubsequence(_ word: String, of text: String) -> Bool {
        var rest = Substring(text)
        for char in word {
            guard let index = rest.firstIndex(of: char) else { return false }
            rest = rest[rest.index(after: index)...]
        }
        return true
    }

    /// The address of `file` of the folder of the VS Code page `editorURL`, like `vscode-remote://127.0.0.1:8123/ws/p/a.swift`.
    /// The proxy keeps the host, so the file has the same remote address as the page.
    static func fileURI(_ editorURL: URL, file: String) -> String? {
        guard let components = URLComponents(url: editorURL, resolvingAgainstBaseURL: false),
              let folder = components.queryItems?.first(where: { $0.name == "folder" })?.value,
              let host = components.host else { return nil }
        var fileURI = URLComponents()
        fileURI.scheme = "vscode-remote"
        fileURI.host = host
        fileURI.port = components.port
        fileURI.path = folder + "/" + file
        return fileURI.string
    }

    /// The address of the VS Code page `editorURL` that also opens `file` of its folder.
    /// VS Code reads `payload` when the page loads, so the page loads again.
    public static func editorURL(_ editorURL: URL, opening file: String) -> URL {
        guard var components = URLComponents(url: editorURL, resolvingAgainstBaseURL: false),
              let uri = fileURI(editorURL, file: file),
              let json = try? JSONSerialization.data(withJSONObject: [["openFile", uri]]),
              let payload = String(data: json, encoding: .utf8)?
                .addingPercentEncoding(withAllowedCharacters: .alphanumerics.union(.init(charactersIn: "-._~")))
        else { return editorURL }
        components.percentEncodedQuery = (components.percentEncodedQuery ?? "") + "&payload=" + payload
        return components.url ?? editorURL
    }

    /// Opens `file` in the VS Code page `editorURL` that runs in `container`, without a new load of the page.
    /// The command line interface of VS Code in the container sends the file to the window, like `code file` in its terminal.
    /// The newest socket belongs to the window that loaded last: the web view of the app.
    public static func openInContainer(_ file: String, editorURL: URL, container: String, runner: CommandRunner) async throws {
        guard let uri = fileURI(editorURL, file: file) else { throw CocoaError(.fileNoSuchFile) }
        let request: [String: Any] = ["type": "open", "fileURIs": [uri], "forceReuseWindow": true]
        let json = String(decoding: try JSONSerialization.data(withJSONObject: request), as: UTF8.self)
        _ = try await runner.runChecked(ContainerManager.tool, ["exec", "--user", "dev", container, "sh", "-c", openScript, "sh", json])
    }

    static let openScript = #"sock=$(ls -t /tmp/vscode-ipc-*.sock 2>/dev/null | head -n 1); [ -n "$sock" ] || exit 3; "#
        + #"exec curl -sf --max-time 5 --unix-socket "$sock" -H 'content-type: application/json' --data "$1" http://localhost/"#
}
