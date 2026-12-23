import Foundation

/// A local branch of a project.
public struct LocalBranch: Codable, Equatable, Identifiable, Sendable {
    public let name: String
    public let date: Date
    public let subject: String
    public var id: String { name }

    public init(name: String, date: Date, subject: String) {
        self.name = name
        self.date = date
        self.subject = subject
    }
}

/// Lists, deletes and resets the local branches of a project with git on the Mac.
/// Git refuses to delete or reset a branch that a worktree has checked out.
public struct GitBranches: Sendable {
    let runner: CommandRunner

    public init(runner: CommandRunner) {
        self.runner = runner
    }

    /// The local branches, the branch with the newest commit first.
    public func list(projectPath: String) async throws -> [LocalBranch] {
        let separator = GitHistory.separator
        let format = ["%(refname:short)", "%(committerdate:unix)", "%(contents:subject)"].joined(separator: separator)
        let result = try await runner.runChecked("git", HostGit.arguments(in: projectPath, [
            "for-each-ref", "--sort=-committerdate", "--format=" + format, "refs/heads"]))
        return result.output.split(separator: "\n").compactMap { line in
            let fields = line.components(separatedBy: separator)
            guard fields.count == 3, let seconds = TimeInterval(fields[1]) else { return nil }
            return LocalBranch(name: fields[0], date: Date(timeIntervalSince1970: seconds), subject: fields[2])
        }
    }

    /// Deletes the branch, also when its commits are on no other branch.
    public func delete(_ branch: String, projectPath: String) async throws {
        try await runner.runChecked("git", HostGit.arguments(in: projectPath, ["branch", "-D", branch]))
    }

    /// Moves the branch to `target`. The commits that only the branch had get lost.
    public func reset(_ branch: String, to target: String, projectPath: String) async throws {
        try await runner.runChecked("git", HostGit.arguments(in: projectPath, ["branch", "--force", branch, target]))
    }
}
