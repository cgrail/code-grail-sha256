import Foundation

/// A repository on GitHub, as `gh repo list --json` gives it, or on another git host with its `address`.
public struct GitHubRepository: Codable, Hashable, Identifiable, Sendable {
    public var id: String { nameWithOwner }
    public let name: String
    /// For example `cgrail/code-grail`. On another git host the address without `https://`.
    public let nameWithOwner: String
    public let description: String?
    public let isPrivate: Bool
    public let isArchived: Bool
    /// The time of the last push. Only `recentRepositories()` reads it.
    public let pushedAt: Date?
    /// The `https` address on another git host. `nil` on GitHub.
    public let address: String?

    public init(name: String, nameWithOwner: String, description: String? = nil,
                isPrivate: Bool = false, isArchived: Bool = false, pushedAt: Date? = nil, address: String? = nil) {
        self.name = name
        self.nameWithOwner = nameWithOwner
        self.description = description
        self.isPrivate = isPrivate
        self.isArchived = isArchived
        self.pushedAt = pushedAt
        self.address = address
    }
}

/// An account or organization that owns repositories on GitHub.
public struct GitHubOwner: Hashable, Sendable {
    public let login: String
    /// The name of the profile, for example `Christian Grail`. `nil` when the profile has none.
    public let name: String?

    /// The name first, because enterprise logins are often only numbers and letters.
    public var title: String { name.map { "\($0) (\(login))" } ?? login }
}

public enum GitHubProjectsError: Error, Equatable, LocalizedError {
    case notInstalled
    case folderExists(String)
    case reservedName(String)
    case gitLFSMissing(String)

    public var errorDescription: String? {
        switch self {
        case .notInstalled:
            return "The GitHub CLI is not installed. Install it with \"brew install gh\", then run \"gh auth login\" in Terminal."
        case .folderExists(let path):
            return "The folder \(path) already exists."
        case .reservedName(let name):
            return "The workspace uses the folder name \"\(name)\" for worktrees. Clone this repository by hand."
        case .gitLFSMissing(let path):
            return "This repository uses Git LFS, but git-lfs is not installed. The clone in \(path) is not complete. Click Install Git LFS to run \"brew install git-lfs\" and check out the files."
        }
    }
}

/// Lists and clones GitHub repositories with the GitHub CLI `gh` on the Mac.
/// It uses the sign-in of `gh`, so the app needs no GitHub token for this.
public struct GitHubProjects: Sendable {
    /// The git host of the sign-in and of the pushes from the containers.
    static let host = "github.com"
    public static let tool = "gh"
    public static let listLimit = 1000

    private let runner: CommandRunner

    public init(runner: CommandRunner) {
        self.runner = runner
    }

    /// The account of the `gh` sign-in first, then its organizations.
    public func owners() async throws -> [GitHubOwner] {
        let user = try await run(["api", "user", "--jq", #".login + "\t" + (.name // "")"#])
        let organizations = try await run(["api", "user/orgs", "--paginate", "--jq", ".[].login"])
        var result: [GitHubOwner] = []
        for line in Self.lines(user) + Self.lines(organizations) {
            let fields = line.split(separator: "\t", maxSplits: 1).map(String.init)
            let owner = GitHubOwner(login: fields[0], name: fields.count > 1 ? fields[1] : nil)
            if !result.contains(where: { $0.login == owner.login }) { result.append(owner) }
        }
        return result
    }

    /// The repositories of `owner`, in the order of `gh`: the most recently changed first.
    public func repositories(owner: String) async throws -> [GitHubRepository] {
        let output = try await run(["repo", "list", owner, "--limit", String(Self.listLimit),
                                    "--json", "name,nameWithOwner,description,isPrivate,isArchived"])
        return try JSONDecoder().decode([GitHubRepository].self, from: Data(output.utf8))
    }

    /// Up to 50 repositories that the account of the `gh` sign-in created, committed to or opened pull requests in.
    public func recentRepositories() async throws -> [GitHubRepository] {
        let query = """
            query { viewer { repositoriesContributedTo(first: 50, includeUserRepositories: true, \
            contributionTypes: [COMMIT, PULL_REQUEST, REPOSITORY]) \
            { nodes { name nameWithOwner description isPrivate isArchived pushedAt } } } }
            """
        let output = try await run(["api", "graphql", "-f", "query=" + query,
                                    "--jq", ".data.viewer.repositoriesContributedTo.nodes"])
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode([GitHubRepository].self, from: Data(output.utf8))
    }

    /// The `limit` repositories with the newest pushes that are not cloned in `rootPath` and not archived.
    /// GitHub does not sort the repositories by their last push, so this sorts them.
    public static func newest(_ repositories: [GitHubRepository], notIn projectPaths: [String], rootPath: String,
                              limit: Int = 3) -> [GitHubRepository] {
        notCloned(repositories, projectPaths: projectPaths, rootPath: rootPath)
            .filter { !$0.isArchived && $0.name != WorkspaceLayout.worktreesFolderName }
            .sorted { ($0.pushedAt ?? .distantPast) > ($1.pushedAt ?? .distantPast) }
            .prefix(limit).map { $0 }
    }

    /// The repositories whose clone folder in `rootPath` is not one of the projects in `projectPaths`.
    public static func notCloned(_ repositories: [GitHubRepository], projectPaths: [String],
                                 rootPath: String) -> [GitHubRepository] {
        let cloned = Set(projectPaths)
        return repositories.filter { !cloned.contains(clonePath(for: $0, rootPath: rootPath)) }
    }

    /// Repositories whose name or description contains `query`, case-insensitive. An empty query keeps all.
    public static func filter(_ repositories: [GitHubRepository], matching query: String) -> [GitHubRepository] {
        let words = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !words.isEmpty else { return repositories }
        return repositories.filter {
            $0.nameWithOwner.localizedCaseInsensitiveContains(words)
                || ($0.description ?? "").localizedCaseInsensitiveContains(words)
        }
    }

    /// The folder of a cloned repository: `<root>/<name>`.
    public static func clonePath(for repository: GitHubRepository, rootPath: String) -> String {
        rootPath + "/" + repository.name
    }

    /// Clones `repository` into `<root>/<name>` and returns that path. Another git host gets no GitHub sign-in.
    /// - Parameters:
    ///   - folderExists: tells if a path already exists.
    ///   - onOutput: gets the output of git while it runs, with the progress in percent.
    @discardableResult
    public func clone(_ repository: GitHubRepository, rootPath: String,
                      folderExists: (String) -> Bool,
                      onOutput: @escaping @Sendable (String) -> Void = { _ in }) async throws -> String {
        guard repository.name != WorkspaceLayout.worktreesFolderName else {
            throw GitHubProjectsError.reservedName(repository.name)
        }
        let path = Self.clonePath(for: repository, rootPath: rootPath)
        guard !folderExists(path) else { throw GitHubProjectsError.folderExists(path) }
        // git shows the progress only to a terminal, unless it gets `--progress`.
        let arguments = ["repo", "clone", repository.nameWithOwner, path, "--", "--progress"]
        let result = if let address = repository.address {
            try await runner.run("git", HostGit.arguments(in: rootPath, ["clone", "--progress", "--", address, path]), onOutput: onOutput)
        } else {
            try await runner.run(Self.tool, arguments, onOutput: onOutput)
        }
        if !result.succeeded && result.errorOutput.contains("git-lfs: command not found") {
            throw GitHubProjectsError.gitLFSMissing(path)
        }
        if repository.address != nil, !result.succeeded { throw CommandError(command: "git clone", result: result) }
        try Self.check(result, arguments)
        return path
    }

    /// The token of the GitHub CLI sign-in. `nil` when the GitHub CLI is missing or not signed in.
    public func signInToken() async -> String? {
        guard let result = try? await runner.run(Self.tool, ["auth", "token", "--hostname", Self.host]),
              result.succeeded else { return nil }
        let token = result.output.trimmingCharacters(in: .whitespacesAndNewlines)
        return token.isEmpty ? nil : token
    }

    /// The name of the profile of the GitHub CLI sign-in. `nil` when the profile has no name or `gh` fails.
    public func profileName() async -> String? {
        guard let result = try? await runner.run(Self.tool, ["api", "user", "--hostname", Self.host, "--jq", #".name // """#]),
              result.succeeded else { return nil }
        let name = result.output.trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? nil : name
    }

    private func run(_ arguments: [String]) async throws -> String {
        let result = try await runner.run(Self.tool, arguments)
        try Self.check(result, arguments)
        return result.output
    }

    private static func check(_ result: CommandResult, _ arguments: [String]) throws {
        // `env` gives 127 when it cannot find the tool.
        if result.status == 127 { throw GitHubProjectsError.notInstalled }
        guard result.succeeded else {
            throw CommandError(command: ([Self.tool] + arguments.prefix(2)).joined(separator: " "), result: result)
        }
    }

    private static func lines(_ text: String) -> [String] {
        text.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }
}
