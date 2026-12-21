import XCTest
@testable import WorkspaceCore

final class GitSyncTests: XCTestCase {
    private let target = Sample.worktree("project1-main", project: "project1")

    func testLabelShowsBehindThenAhead() {
        XCTAssertEqual(BranchSync(ahead: 1, behind: 3).label, "↓3 ↑1")
        XCTAssertEqual(BranchSync(ahead: 0, behind: 2).label, "↓2")
        XCTAssertEqual(BranchSync(ahead: 0, behind: 0).label, "")
    }

    func testSummaryShowsAheadThenBehind() {
        XCTAssertEqual(BranchSync(ahead: 1, behind: 3).summary, "1 ahead, 3 behind")
        XCTAssertEqual(BranchSync(ahead: 0, behind: 2).summary, "2 behind")
        XCTAssertEqual(BranchSync(ahead: 0, behind: 0).summary, "Up to date")
    }

    func testLastFetchIsTheTimeOfFetchHead() throws {
        let project = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: project) }
        try FileManager.default.createDirectory(at: project.appendingPathComponent(".git"), withIntermediateDirectories: true)
        XCTAssertNil(GitSync.lastFetch(projectPath: project.path))
        let fetched = Date(timeIntervalSince1970: 1_700_000_000)
        FileManager.default.createFile(atPath: project.path + "/.git/FETCH_HEAD", contents: Data(),
                                       attributes: [.modificationDate: fetched])
        XCTAssertEqual(GitSync.lastFetch(projectPath: project.path), fetched)
    }

    func testFastForwardOnlyWhenBehindWithoutOwnCommits() {
        XCTAssertTrue(BranchSync(ahead: 0, behind: 2).canFastForward)
        XCTAssertFalse(BranchSync(ahead: 1, behind: 2).canFastForward)
        XCTAssertFalse(BranchSync(ahead: 0, behind: 0).canFastForward)
    }

    func testPushShowsTheCommitsThatTheRemoteDoesNotHave() async throws {
        XCTAssertEqual(BranchSync.pushDetail(BranchSync(ahead: 3, behind: 1)), "3 commits not pushed")
        XCTAssertEqual(BranchSync.pushDetail(BranchSync(ahead: 1, behind: 0)), "1 commit not pushed")
        XCTAssertNil(BranchSync.pushDetail(BranchSync(ahead: 0, behind: 2)))
        XCTAssertEqual(BranchSync.pushDetail(nil), "The branch is not on the remote")

        let runner = FakeRunner()
        try await GitSync(runner: runner).push(target, hasUpstream: true)
        try await GitSync(runner: runner).push(target, hasUpstream: false)
        let signIn = ["-c", "credential.helper=", "-c", "credential.helper=!gh auth git-credential"]
        XCTAssertEqual(runner.calls, [["git"] + HostGit.arguments(in: target.path, signIn + ["push", "--quiet"]),
                                      ["git"] + HostGit.arguments(in: target.path, signIn + ["push", "--quiet", "--set-upstream", "origin", "HEAD"])])
    }

    func testFetchesAllRemotesWithTheGitHubSignIn() async throws {
        let runner = FakeRunner()
        try await GitSync(runner: runner).fetch(projectPath: target.projectPath)
        XCTAssertEqual(runner.calls, [["git"] + HostGit.arguments(in: target.projectPath, [
            "-c", "credential.helper=", "-c", "credential.helper=!gh auth git-credential",
            "fetch", "--all", "--prune", "--quiet"])])
    }

    func testStatusReadsAheadAndBehind() async {
        let runner = FakeRunner()
        runner.on(["git", "-C", target.path], output: "2\t5\n")
        let sync = await GitSync(runner: runner).status(of: target)
        XCTAssertEqual(sync, BranchSync(ahead: 2, behind: 5))
    }

    func testStatusIsNilWithoutUpstream() async {
        let runner = FakeRunner()
        runner.on(["git", "-C", target.path], status: 128, errorOutput: "fatal: no upstream configured")
        let sync = await GitSync(runner: runner).status(of: target)
        XCTAssertNil(sync)
    }

    func testUpdateOnlyFastForwards() async throws {
        let runner = FakeRunner()
        try await GitSync(runner: runner).update(target)
        XCTAssertEqual(runner.calls, [["git"] + HostGit.arguments(in: target.path, ["merge", "--ff-only", "@{upstream}"])])
    }

    func testUpdateThrowsWhenGitRefuses() async {
        let runner = FakeRunner()
        runner.on(["git", "-C", target.path], status: 128, errorOutput: "fatal: Not possible to fast-forward")
        do {
            try await GitSync(runner: runner).update(target)
            XCTFail("expected an error")
        } catch {
            XCTAssertTrue(error.localizedDescription.contains("Not possible to fast-forward"))
        }
    }

    func testBranchesDropTheRemoteNameAndHead() async throws {
        let runner = FakeRunner()
        runner.on(["git"], output: """
            refs/heads/main
            refs/heads/feature/login
            refs/remotes/origin/HEAD
            refs/remotes/origin/main
            refs/remotes/origin/fix-1

            """)
        let branches = try await GitSync(runner: runner).branches(projectPath: target.projectPath)
        XCTAssertEqual(branches, ["feature/login", "fix-1", "main"])
    }

    func testFetchPullRequestIntoLocalBranch() async throws {
        let runner = FakeRunner()
        try await GitSync(runner: runner).fetchPullRequest(12, projectPath: target.projectPath)
        XCTAssertEqual(runner.calls.first?.suffix(4), ["fetch", "--quiet", "origin", "pull/12/head:pr-12"])
        XCTAssertTrue(runner.calls.first?.contains("credential.helper=!gh auth git-credential") ?? false)
    }
}
