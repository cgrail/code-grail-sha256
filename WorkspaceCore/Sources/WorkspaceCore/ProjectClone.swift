import Foundation

/// A clone from GitHub or another git host. It has a row in the sidebar from its start until the project is ready or the user removes it.
public struct ProjectClone: Equatable, Identifiable, Sendable {
    public enum State: Equatable, Sendable {
        case running
        /// The clone is there, but the next scan did not find the project yet.
        case finished
        /// With `missesGitLFS`, the folder of the clone stays, without its large files.
        case failed(message: String, missesGitLFS: Bool)
    }

    public let repository: GitHubRepository
    public let options: CloneOptions
    /// The folder of the new project.
    public let path: String
    public let logPath: String
    public let startedAt: Date
    public var log = StartLog()
    public var state = State.running

    public init(repository: GitHubRepository, options: CloneOptions, rootPath: String, logPath: String, startedAt: Date = .now) {
        self.repository = repository
        self.options = options
        path = GitHubProjects.clonePath(for: repository, rootPath: rootPath)
        self.logPath = logPath
        self.startedAt = startedAt
    }

    /// The sidebar selection of the clone.
    public var id: String { "clone:" + path }

    /// One short line for the sidebar, for example "Receiving objects: 45%".
    public var status: String {
        if case .failed = state { return "Clone failed" }
        let line = log.lastLine
        guard let percent = line.firstIndex(of: "%") else { return "Cloning…" }
        return line[...percent].split(separator: " ").joined(separator: " ")
    }

    public mutating func fail(_ error: Error) {
        let missesGitLFS = if case .gitLFSMissing = error as? GitHubProjectsError { true } else { false }
        state = .failed(message: error.localizedDescription, missesGitLFS: missesGitLFS)
    }

    /// `true` while the folder has a `.git` folder but not all files. No editor must start in it.
    var isIncomplete: Bool {
        switch state {
        case .running, .failed(_, missesGitLFS: true): true
        case .finished, .failed: false
        }
    }

    /// The projects without the folders of clones that are not complete.
    public static func complete(_ projects: [Project], clones: [ProjectClone]) -> [Project] {
        let paths = Set(clones.filter(\.isIncomplete).map(\.path))
        return projects.filter { !paths.contains($0.path) }
    }
}
