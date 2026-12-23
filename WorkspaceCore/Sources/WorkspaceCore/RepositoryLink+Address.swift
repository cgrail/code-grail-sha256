import Foundation

/// The addresses that the user types into **Clone a Repository** on **Home**.
extension RepositoryLink {
    /// `file` and `ext` are not here: `ext` runs a command.
    static let schemes: Set<String> = ["https", "http", "ssh", "git"]
    /// Hosts whose repositories always have the path `owner/name`, so the rest of the path is a page of the repository.
    static let ownerAndNameHosts: Set<String> = ["bitbucket.org", "codeberg.org", "git.sr.ht"]

    /// The repository of an address on any git host: a web address, also of a page in the repository, an SSH address,
    /// or `owner/name` for GitHub. The start page of git.kernel.org gives the Linux kernel.
    /// `nil` for another address without a repository, and for one with a password,
    /// because git keeps the address in the settings of the clone.
    public init?(address: String) {
        let text = address.trimmingCharacters(in: .whitespacesAndNewlines)
        // `git@host:path` is no URL. The path can start in the home folder of the user, so git gets it as it is.
        if let ssh = text.wholeMatch(of: #/\w[\w.+-]*@(\w[\w.-]*):([^\s:]+)/#) {
            let parts = ssh.2.split(separator: "/").map(String.init)
            self.init(host: ssh.1.lowercased(), parts: parts, address: text)
            return
        }
        let words = text.split(separator: "/", omittingEmptySubsequences: false)
        if words.count == 2, Self.isPlain(String(words[0])), !words[0].contains(".") {
            self.init(host: GitHubProjects.host, parts: words.map(String.init), address: text)
            return
        }
        guard var url = URLComponents(string: text.contains("://") ? text : "https://" + text),
              let scheme = url.scheme?.lowercased(), Self.schemes.contains(scheme),
              let host = url.host?.lowercased(), !host.isEmpty, url.password == nil else { return nil }
        // The start page lists many repositories. The clone view shows the full name before the clone starts.
        if host == "git.kernel.org", ["", "/"].contains(url.path) { url.path = "/pub/scm/linux/kernel/git/torvalds/linux.git" }
        var parts = url.percentEncodedPath.split(separator: "/").map(String.init)
        if Self.ownerAndNameHosts.contains(host) {
            parts = Array(parts.prefix(2))
        } else if let end = parts.firstIndex(where: { $0.hasSuffix(".git") }) {
            parts = Array(parts[...end])
        } else if let page = parts.firstIndex(of: "-") {
            // GitLab: `group/name/-/tree/main`.
            parts = Array(parts[..<page])
        }
        url.percentEncodedPath = "/" + parts.joined(separator: "/")
        url.query = nil
        url.fragment = nil
        guard let address = url.string else { return nil }
        self.init(host: host, parts: parts.map { $0.removingPercentEncoding ?? $0 }, address: address)
    }

    /// GitHub gets no address, because the GitHub CLI clones from there.
    private init?(host: String, parts: [String], address: String) {
        let isGitHub = [GitHubProjects.host, "www." + GitHubProjects.host].contains(host)
        var parts = isGitHub ? Array(parts.prefix(2)) : parts
        guard var name = parts.popLast() else { return nil }
        if name.hasSuffix(".git") { name.removeLast(4) }
        parts.append(name)
        let folder = Self.folderName(name)
        guard !folder.isEmpty else { return nil }
        if isGitHub {
            guard parts.count == 2, Self.isPlain(parts[0]), !parts[0].hasPrefix("-"),
                  name.unicodeScalars.allSatisfy(Self.plainCharacters.contains) else { return nil }
        }
        self.init(repository: GitHubRepository(name: folder, nameWithOwner: (isGitHub ? parts : [host] + parts).joined(separator: "/"),
                                               address: isGitHub ? nil : address))
    }

    /// The folder for a repository with any name. The app does not show hidden folders, so `.github` gives `github`.
    static func folderName(_ name: String) -> String {
        let safe = name.unicodeScalars.map { plainCharacters.contains($0) || $0 == "+" ? String($0) : "-" }.joined()
        return String(safe.drop { $0 == "." || $0 == "-" })
    }

    /// The link with another folder, `owner-name`, when a project from another address has the folder,
    /// for example a fork, or when the workspace uses the name.
    public func withFreeFolder(in snapshot: WorkspaceSnapshot, runner: CommandRunner) async -> RepositoryLink {
        let path = GitHubProjects.clonePath(for: repository, rootPath: snapshot.rootPath)
        if snapshot.projects.contains(where: { $0.path == path }) {
            let origin = try? await runner.run("git", HostGit.arguments(in: path, ["config", "--get", "remote.origin.url"]))
            let cloned = origin.flatMap { RepositoryLink(address: $0.output) }?.repository.nameWithOwner
            if cloned?.lowercased() == repository.nameWithOwner.lowercased() { return self }
        } else if repository.name != WorkspaceLayout.worktreesFolderName {
            return self
        }
        let folder = Self.folderName(repository.nameWithOwner.split(separator: "/").suffix(2).joined(separator: "-"))
        return RepositoryLink(repository: GitHubRepository(name: folder, nameWithOwner: repository.nameWithOwner, address: repository.address))
    }
}
