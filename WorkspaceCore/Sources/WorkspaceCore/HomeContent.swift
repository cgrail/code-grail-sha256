import Foundation

/// The lists of the home page. The app saves them, so that the page shows the last ones while it reads new ones.
public struct HomeContent: Codable, Equatable, Sendable {
    /// The projects of the last load. The page shows them until the first scan of the workspace ends.
    public var projects: [Project] = []
    /// The last commits of the main branch, by project path.
    public var commits: [String: [Commit]] = [:]
    public var changes: [RecentChange] = []
    /// `nil` until the first answer of GitHub, so the card shows "Loading…".
    public var repositories: [GitHubRepository]?
    public var disk: WorkspaceDiskUsage?
    /// The logins of the GitHub account and its organizations. `nil` until the first answer of GitHub.
    public var gitHubOwners: [String]?

    public init() {}

    /// `~/Library/Application Support/CodeGrail/home.json`.
    public static var standardURL: URL { AppFolders.applicationSupport.appendingPathComponent("home.json") }

    /// Returns no lists when the file is missing or cannot be read.
    public static func load(from url: URL = standardURL) -> HomeContent {
        (try? Data(contentsOf: url)).flatMap { try? JSONDecoder().decode(HomeContent.self, from: $0) } ?? HomeContent()
    }

    public func save(to url: URL = standardURL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(self).write(to: url, options: .atomic)
    }
}

extension HomeFeed {
    /// Reads the lists of all projects at the same time. `disk` stays as in `old`.
    /// When GitHub does not answer, for example offline, its lists stay as in `old` too.
    public func content(of projects: [Project], old: HomeContent) async -> HomeContent {
        async let gitHubAnswer = try? GitHubProjects(runner: runner).recentRepositories()
        async let owners = try? GitHubProjects(runner: runner).owners()
        var content = old
        content.projects = projects
        content.commits = [:]
        var changes: [RecentChange] = []
        await withTaskGroup(of: (String, [Commit], [RecentChange]).self) { group in
            for path in projects.map(\.path) {
                group.addTask {
                    async let commits = commits(of: path)
                    async let branches = branches(of: path)
                    async let pullRequests = pullRequests(of: path)
                    return await (path, commits, branches + pullRequests)
                }
            }
            for await (path, commits, projectChanges) in group {
                content.commits[path] = commits
                changes += projectChanges
            }
        }
        let repositories = await gitHubAnswer
        if repositories == nil, !changes.contains(where: \.isPullRequest) {
            let paths = Set(projects.map(\.path))
            changes += old.changes.filter { $0.isPullRequest && paths.contains($0.projectPath) }
        }
        content.repositories = repositories ?? old.repositories ?? []
        content.changes = Self.newest(changes)
        content.gitHubOwners = await owners?.map(\.login) ?? old.gitHubOwners
        return content
    }
}
