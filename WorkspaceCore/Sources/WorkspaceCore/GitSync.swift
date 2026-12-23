import Foundation

/// How far a branch is from its upstream branch.
public struct BranchSync: Codable, Equatable, Sendable {
    public let ahead: Int
    public let behind: Int

    public init(ahead: Int, behind: Int) {
        self.ahead = ahead
        self.behind = behind
    }

    /// For example `1 ahead, 3 behind`, or `Up to date`.
    public var summary: String {
        let parts = [ahead > 0 ? "\(ahead) ahead" : nil, behind > 0 ? "\(behind) behind" : nil].compactMap { $0 }
        return parts.isEmpty ? "Up to date" : parts.joined(separator: ", ")
    }

    /// The line under **Push** for a branch with `sync`, or `nil` when the branch has nothing to push.
    /// A branch without an upstream branch (`nil`) has no count: the push makes the upstream branch.
    public static func pushDetail(_ sync: BranchSync?) -> String? {
        guard let sync else { return "The branch is not on the remote" }
        return sync.ahead == 0 ? nil : "\(sync.ahead) \(sync.ahead == 1 ? "commit" : "commits") not pushed"
    }

    /// The branch is behind and has no own commits, so a fast-forward brings it up to date.
    public var canFastForward: Bool { behind > 0 && ahead == 0 }

    /// For example `↓3 ↑1`. Empty when the branch is up to date.
    public var label: String {
        [behind > 0 ? "↓\(behind)" : nil, ahead > 0 ? "↑\(ahead)" : nil]
            .compactMap { $0 }
            .joined(separator: " ")
    }
}

/// Fetches, compares and updates branches with git on the Mac.
public struct GitSync: Sendable {
    let runner: CommandRunner

    public init(runner: CommandRunner) {
        self.runner = runner
    }

    /// Signs in to GitHub over HTTPS with the sign-in of the GitHub CLI, like `gh repo clone` does.
    /// Only `gh` gives the password: other credential helpers do not run.
    static let gitHubSignIn = ["-c", "credential.helper=", "-c", "credential.helper=!gh auth git-credential"]

    /// Fetches all remotes of a project. All worktrees of the project share the fetched branches.
    public func fetch(projectPath: String) async throws {
        try await runner.runChecked("git", HostGit.arguments(in: projectPath, Self.gitHubSignIn + ["fetch", "--all", "--prune", "--quiet"]))
    }

    /// The time of the last fetch of a project, also of a fetch in a terminal or a container:
    /// git writes `.git/FETCH_HEAD` on each fetch. `nil` before the first fetch.
    public static func lastFetch(projectPath: String) -> Date? {
        try? FileManager.default.attributesOfItem(atPath: projectPath + "/.git/FETCH_HEAD")[.modificationDate] as? Date
    }

    /// `nil` when the branch has no upstream branch or git fails.
    public func status(of target: EditorTarget, against other: String = "@{upstream}") async -> BranchSync? {
        let arguments = HostGit.arguments(in: target.path, ["rev-list", "--left-right", "--count", "HEAD..." + other])
        guard let result = try? await runner.run("git", arguments), result.succeeded else { return nil }
        let counts = result.output.split(whereSeparator: \.isWhitespace).compactMap { Int($0) }
        guard counts.count == 2 else { return nil }
        return BranchSync(ahead: counts[0], behind: counts[1])
    }

    /// Local and remote branch names without the remote name, for example `feature1` for `origin/feature1`.
    /// `git worktree add` creates a local branch that tracks a remote branch of the same name.
    public func branches(projectPath: String) async throws -> [String] {
        let result = try await runner.runChecked("git", HostGit.arguments(in: projectPath, [
            "for-each-ref", "--format=%(refname)", "refs/heads", "refs/remotes"]))
        let names = result.output.split(separator: "\n").compactMap { ref -> String? in
            if ref.hasPrefix("refs/heads/") { return String(ref.dropFirst("refs/heads/".count)) }
            // refs/remotes/<remote>/<branch>
            let parts = ref.split(separator: "/", maxSplits: 3)
            guard parts.count == 4, parts[3] != "HEAD" else { return nil }
            return String(parts[3])
        }
        return Array(Set(names)).sorted()
    }

    /// The local branch for a pull request, for example `pr-12`.
    public static func pullRequestBranch(_ number: Int) -> String { "pr-\(number)" }

    /// Fetches the head of pull request `number` from GitHub into the local branch `pr-<number>`.
    /// shortcut: the remote must be `origin` and the branch has no upstream; use the PR's head remote when forks matter.
    public func fetchPullRequest(_ number: Int, projectPath: String) async throws {
        try await runner.runChecked("git", HostGit.arguments(in: projectPath, Self.gitHubSignIn + [
            "fetch", "--quiet", "origin", "pull/\(number)/head:\(Self.pullRequestBranch(number))"]))
    }

    /// Pushes the branch to its upstream branch. A branch without one gets the branch of the same name on `origin`.
    /// shortcut: a new upstream branch is always on `origin`; ask for the remote if projects have more remotes.
    public func push(_ target: EditorTarget, hasUpstream: Bool) async throws {
        let push = hasUpstream ? ["push", "--quiet"] : ["push", "--quiet", "--set-upstream", "origin", "HEAD"]
        try await runner.runChecked("git", HostGit.arguments(in: target.path, Self.gitHubSignIn + push))
    }

    /// Moves the branch to its upstream branch. Git refuses when the branches went apart
    /// or when changes that are not committed are in the way.
    public func update(_ target: EditorTarget) async throws {
        try await runner.runChecked("git", HostGit.arguments(in: target.path, ["merge", "--ff-only", "@{upstream}"]))
    }
}
