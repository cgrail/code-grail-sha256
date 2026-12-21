import Foundation

/// One line of **Open Quickly**: a page of the sidebar, a project, a folder, a file of a folder, or an action.
public struct QuickOpenItem: Hashable, Identifiable, Sendable {
    public enum Kind: Int, Hashable, Sendable {
        case page, project, folder, file, action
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
    public var action: QuickAction?

    public var id: String { selection + "\u{0}" + (file ?? "") + "\u{0}" + title }
}

/// Finds projects, folders and files of all projects, like the command palette of VS Code.
public enum QuickOpen {
    /// The most files of one folder. A folder with more is most likely full of data or dependencies.
    // shortcut: larger folders show only their first files; read them in pages if people ask.
    static let fileLimit = 20_000

    /// A suggestion of the search field in the toolbar can only put text into the field.
    /// This text names the result at `index`: an invisible mark that nobody types, then the number.
    public static func completion(index: Int) -> String { completionMark + String(index) }

    /// The index of the result that the user picked in the suggestions of the toolbar, or `nil` for typed text.
    public static func pickedIndex(_ text: String) -> Int? {
        guard text.hasPrefix(completionMark) else { return nil }
        return Int(text.dropFirst(completionMark.count))
    }

    static let completionMark = "\u{2063}"

    /// The pages of the sidebar that are not a project: **Home**, **Terminal** and **Settings**, with their selections.
    public static func pages(home: String, terminal: String, settings: String) -> [QuickOpenItem] {
        [("Home", home), ("Terminal", terminal), ("Settings", settings)].map {
            QuickOpenItem(kind: .page, title: $0.0, detail: "Page", selection: $0.1, file: nil)
        }
    }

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
}
