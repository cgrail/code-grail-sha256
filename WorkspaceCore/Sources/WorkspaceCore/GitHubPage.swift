import Foundation

/// The GitHub page of a worktree: its pull request if it has one, else its branch.
public struct GitHubPage: Sendable {
    let runner: CommandRunner

    public init(runner: CommandRunner) {
        self.runner = runner
    }

    /// `nil` when `origin` of the worktree in `path` is not on GitHub.
    /// A worktree without a branch, or with a branch that is not on `origin` yet, gets the page of the repository.
    public func url(in path: String, branch: String?) async -> URL? {
        guard let remote = try? await runner.run("git", HostGit.arguments(in: path, ["config", "--get", "remote.origin.url"])),
              let repository = HomeFeed.gitHubRepository(remoteURL: remote.output) else { return nil }
        let base = "https://github.com/" + repository
        guard let branch else { return URL(string: base) }
        if branch.hasPrefix("pr-"), let number = Int(branch.dropFirst(3)) {
            return URL(string: base + "/pull/\(number)")
        }
        // Pull requests from forks can have the head branch `main` too, so the main branch shows its own page.
        if await GitSync(runner: runner).mainBranch(in: path) != "origin/" + branch,
           let result = try? await runner.run(GitHubProjects.tool, [
            "pr", "list", "--repo", repository, "--head", branch, "--state", "all", "--limit", "1",
            "--json", "url", "--jq", ".[0].url // empty"]),
           result.succeeded, let url = URL(string: result.output.trimmingCharacters(in: .whitespacesAndNewlines)),
           url.scheme == "https" {
            return url
        }
        // GitHub shows an error page for a branch that it does not have. The remote branches come from the last fetch.
        let remoteBranch = try? await runner.run("git", HostGit.arguments(in: path, ["rev-parse", "--verify", "--quiet", "refs/remotes/origin/" + branch]))
        guard remoteBranch?.succeeded == true else { return URL(string: base) }
        let path = branch.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? branch
        return URL(string: base + "/tree/" + path)
    }
}
