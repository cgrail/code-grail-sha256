import Foundation

/// The link of **Open with GitHub Desktop** on github.com, like
/// `x-github-client://openRepo/https://github.com/owner/name?branch=main`, or an address that the user typed on **Home**.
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

    /// The repository of an `https` address on any git host. It can also be the address of a page in the repository.
    /// The start page of git.kernel.org gives the Linux kernel.
    /// `nil` for another address without a repository, and for one with a password,
    /// because git keeps the address in the settings of the clone.
    public init?(address: String) {
        guard var url = URLComponents(string: address.trimmingCharacters(in: .whitespacesAndNewlines)),
              url.scheme?.lowercased() == "https", let host = url.host?.lowercased(), !host.isEmpty, url.password == nil
        else { return nil }
        let isGitHub = host == GitHubProjects.host || host == "www." + GitHubProjects.host
        // The start page lists many repositories. The clone view shows the full name before the clone starts.
        if host == "git.kernel.org", ["", "/"].contains(url.path) { url.path = "/pub/scm/linux/kernel/git/torvalds/linux.git" }
        var parts = url.path.split(separator: "/").map(String.init)
        if isGitHub {
            parts = Array(parts.prefix(2))
        } else if let end = parts.firstIndex(where: { $0.hasSuffix(".git") }) {
            parts = Array(parts[...end])
        }
        url.path = "/" + parts.joined(separator: "/")
        url.query = nil
        url.fragment = nil
        guard var name = parts.popLast() else { return nil }
        if name.hasSuffix(".git") { name.removeLast(4) }
        parts.append(name)
        guard Self.isPlain(name), !isGitHub || (parts.count == 2 && Self.isPlain(parts[0])) else { return nil }
        repository = GitHubRepository(name: name, nameWithOwner: (isGitHub ? parts : [host] + parts).joined(separator: "/"),
                                      address: isGitHub ? nil : url.string)
        branch = nil
    }

    /// `true` for a name that is safe as a folder name and in a command.
    private static func isPlain(_ name: String) -> Bool {
        let plain = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "._-"))
        return !name.isEmpty && !name.hasPrefix(".") && name.unicodeScalars.allSatisfy(plain.contains)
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
