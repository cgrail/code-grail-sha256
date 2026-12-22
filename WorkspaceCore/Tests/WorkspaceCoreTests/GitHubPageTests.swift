import XCTest
@testable import WorkspaceCore

final class GitHubPageTests: XCTestCase {
    private let path = "/ws/worktrees/project1-feature"

    private func runner(pullRequest: String = "") -> FakeRunner {
        let runner = FakeRunner()
        runner.on(["git"] + HostGit.arguments(in: path, ["config"]), output: "git@github.com:me/project1.git\n")
        runner.on(["gh", "pr", "list"], output: pullRequest)
        return runner
    }

    func testABranchWithAPullRequestOpensThePullRequest() async {
        let runner = runner(pullRequest: "https://github.com/me/project1/pull/7\n")
        let url = await GitHubPage(runner: runner).url(in: path, branch: "feature")
        XCTAssertEqual(url?.absoluteString, "https://github.com/me/project1/pull/7")
        XCTAssertEqual(runner.calls.last?.prefix(7), ["gh", "pr", "list", "--repo", "me/project1", "--head", "feature"])
    }

    func testABranchWithoutAPullRequestOpensTheBranch() async {
        let url = await GitHubPage(runner: runner()).url(in: path, branch: "fix/login")
        XCTAssertEqual(url?.absoluteString, "https://github.com/me/project1/tree/fix/login")
    }

    func testABranchThatIsNotOnGitHubOpensTheRepository() async {
        let runner = runner()
        runner.on(["git"] + HostGit.arguments(in: path, ["rev-parse"]), status: 1)
        let url = await GitHubPage(runner: runner).url(in: path, branch: "new-idea")
        XCTAssertEqual(url?.absoluteString, "https://github.com/me/project1")
    }

    func testNoBranchOpensTheRepository() async {
        let url = await GitHubPage(runner: runner()).url(in: path, branch: nil)
        XCTAssertEqual(url?.absoluteString, "https://github.com/me/project1")
    }

    func testTheMainBranchDoesNotLookForPullRequests() async {
        let runner = runner(pullRequest: "https://github.com/fork/project1/pull/9\n")
        let url = await GitHubPage(runner: runner).url(in: path, branch: "main")
        XCTAssertEqual(url?.absoluteString, "https://github.com/me/project1/tree/main")
        XCTAssertFalse(runner.calls.contains { $0.first == "gh" })
    }

    func testAPullRequestBranchOpensItsPullRequest() async {
        let url = await GitHubPage(runner: runner()).url(in: path, branch: "pr-12")
        XCTAssertEqual(url?.absoluteString, "https://github.com/me/project1/pull/12")
    }

    func testOtherHostsHaveNoPage() async {
        let runner = FakeRunner()
        runner.on(["git"], output: "https://gitlab.com/me/project1.git\n")
        let url = await GitHubPage(runner: runner).url(in: path, branch: "feature")
        XCTAssertNil(url)
    }
}
