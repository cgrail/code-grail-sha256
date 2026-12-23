import Foundation

/// The lists that **Overview** of a folder and the page of a project showed last.
public struct OverviewContent: Codable, Equatable, Sendable {
    /// How many commits the history card shows.
    public static let shownCommits = 5

    public var commits: [Commit] = []
    public var files: [ChangedFile] = []
    public var mainStatus: MainStatus?
    /// Only for the page of a project, like the lists below.
    public var branches: [LocalBranch] = []
    /// The open pull requests, also the ones that a worktree has.
    public var pullRequests: [PullRequest] = []
    public var gitHubURL: URL?

    public init() {}
}

/// The last lists of each **Overview**. The app saves them, so that the page shows them while it reads new ones.
public struct OverviewCache: Codable, Equatable, Sendable {
    private var folders: [String: OverviewContent] = [:]

    public init() {}

    /// The lists of the folder in `path`. The page of a project and its main checkout have the same path.
    public subscript(path: String) -> OverviewContent {
        get { folders[path] ?? OverviewContent() }
        set { folders[path] = newValue }
    }

    /// Removes the lists of the folders that are not in `projects`, for example of removed worktrees.
    public mutating func keep(_ projects: [Project]) {
        let paths = Set(projects.flatMap { [$0.mainCheckout] + $0.worktrees }.map(\.path))
        folders = folders.filter { paths.contains($0.key) }
    }

    /// `~/Library/Application Support/CodeGrail/overviews.json`.
    public static var standardURL: URL { AppFolders.applicationSupport.appendingPathComponent("overviews.json") }

    /// Returns no lists when the file is missing or cannot be read.
    public static func load(from url: URL = standardURL) -> OverviewCache {
        (try? Data(contentsOf: url)).flatMap { try? JSONDecoder().decode(OverviewCache.self, from: $0) } ?? OverviewCache()
    }

    public func save(to url: URL = standardURL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(self).write(to: url, options: .atomic)
    }
}
