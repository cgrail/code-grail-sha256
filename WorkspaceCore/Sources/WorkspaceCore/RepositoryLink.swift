import Foundation

/// The link of **Open with GitHub Desktop** on github.com, like
/// `x-github-client://openRepo/https://github.com/owner/name?branch=main`, or an address that the user typed on **Home**
/// (`RepositoryLink+Address.swift`).
/// The app opens the project of the link.
public struct RepositoryLink: Equatable, Sendable {
    public static let scheme = "x-github-client"
    public let repository: GitHubRepository
    public let branch: String?

    /// `nil` for another link. Any web page can send the link, so only plain names of a github.com repository pass.
    public init?(_ url: URL) {
        let prefix = Self.scheme + "://openrepo/"
        let text = url.absoluteString
        guard text.lowercased().hasPrefix(prefix),
              let inner = URLComponents(string: String(text.dropFirst(prefix.count))),
              inner.scheme == "https", inner.host?.lowercased() == "github.com" else { return nil }
        var parts = inner.path.split(separator: "/").map(String.init)
        if parts.count == 2, parts[1].hasSuffix(".git") { parts[1].removeLast(4) }
        guard parts.count == 2, parts.allSatisfy(Self.isPlain) else { return nil }
        repository = GitHubRepository(name: parts[1], nameWithOwner: parts[0] + "/" + parts[1])
        branch = inner.queryItems?.first { $0.name == "branch" }?.value
    }

    /// `true` for a name that is safe as a folder name and in a command.
    static func isPlain(_ name: String) -> Bool {
        !name.isEmpty && !name.hasPrefix(".") && name.unicodeScalars.allSatisfy(plainCharacters.contains)
    }

    static let plainCharacters = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "._-"))

    init(repository: GitHubRepository) {
        self.repository = repository
        branch = nil
    }

    /// What the sidebar selects: the folder of the project on `branch`, else the page of the project.
    /// `nil` when the workspace folder has no clone of the repository.
    public func selection(in snapshot: WorkspaceSnapshot) -> String? {
        let path = GitHubProjects.clonePath(for: repository, rootPath: snapshot.rootPath)
        guard let project = snapshot.projects.first(where: { $0.path == path }) else { return nil }
        let folder = ([project.mainCheckout] + project.worktrees).first { branch != nil && $0.branch == branch }
        return folder?.path ?? WorkspaceSnapshot.selection(ofProject: project.path)
    }
}
