import Foundation

/// Where the `origin` of a project is, on any git host.
public struct ProjectRemote: Codable, Hashable, Sendable {
    /// The page of the repository in the browser.
    public let url: URL
    public let host: String
    /// The account or the group, for example `Codeberg`. `nil` for a repository without one.
    public let owner: String?

    /// `nil` for a remote without a web page, like a folder. A container can write the address, so the page is always `http` or `https`.
    init?(address: String) {
        guard let repository = RepositoryLink(address: address)?.repository else { return nil }
        let path = repository.address == nil ? GitHubProjects.host + "/" + repository.nameWithOwner : repository.nameWithOwner
        var parts = path.split(separator: "/").map(String.init)
        var page = URLComponents()
        page.scheme = "https"
        page.host = parts[0]
        page.path = "/" + parts.dropFirst().joined(separator: "/")
        // A web address keeps its port, for example of a git server in the local network.
        if let web = repository.address.flatMap(URLComponents.init(string:)), let scheme = web.scheme, ["http", "https"].contains(scheme) {
            page.scheme = scheme
            page.port = web.port
        }
        guard let url = page.url else { return nil }
        self.url = url
        host = parts.removeFirst()
        // Azure DevOps has `_git` before the name.
        owner = parts.dropLast().last { $0 != "_git" }
    }

    /// For example "Codeberg on codeberg.org". `nil` for a GitHub repository of `gitHubOwners`, the user and the organizations of the user.
    public func context(gitHubOwners: [String]) -> String? {
        if host == GitHubProjects.host, let owner, gitHubOwners.contains(where: { $0.lowercased() == owner.lowercased() }) { return nil }
        return owner.map { $0 + " on " + host } ?? host
    }
}

/// Reads what a project is about from its README file.
public enum ProjectReadme {
    private static let maxCharacters = 300

    /// The first paragraph of text, without titles, pictures and lists. `nil` when there is none.
    public static func summary(in folder: String, read: (String) -> String? = ProjectFile.read) -> String? {
        guard let text = ["README.md", "readme.md", "README", "README.rst", "README.txt"].compactMap({ read(folder + "/" + $0) }).first
        else { return nil }
        for paragraph in text.replacing("\r\n", with: "\n").split(separator: "\n\n") {
            let lines = paragraph.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            guard let first = lines.first, let character = first.first,
                  character.isLetter || first.hasPrefix("**") || (first.hasPrefix("[") && !first.hasPrefix("[![")),
                  // A line of `=` or `-` makes the line above it a title.
                  !lines.contains(where: { line in line.allSatisfy { $0 == "=" } || line.allSatisfy { $0 == "-" } }) else { continue }
            let joined = lines.joined(separator: " ")
            let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnly)
            let plain = (try? AttributedString(markdown: joined, options: options)).map { String($0.characters) } ?? joined
            return plain.count > maxCharacters ? plain.prefix(maxCharacters) + "…" : plain
        }
        return nil
    }
}
