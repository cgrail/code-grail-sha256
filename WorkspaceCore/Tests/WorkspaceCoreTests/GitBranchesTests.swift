import XCTest
@testable import WorkspaceCore

final class GitBranchesTests: XCTestCase {
    private let path = Sample.project("project1").path

    func testListReadsNameDateAndSubject() async throws {
        let runner = FakeRunner()
        let s = GitHistory.separator
        runner.on(["git"], output: "test\(s)100\(s)Fix it\nmain\(s)50\(s)Start\nbroken line\n")
        let branches = try await GitBranches(runner: runner).list(projectPath: path)
        XCTAssertEqual(branches.map(\.name), ["test", "main"])
        XCTAssertEqual(branches[1], LocalBranch(name: "main", date: Date(timeIntervalSince1970: 50), subject: "Start"))
        XCTAssertEqual(runner.calls.first?.suffix(4), ["for-each-ref", "--sort=-committerdate",
                                                      "--format=%(refname:short)\(s)%(committerdate:unix)\(s)%(contents:subject)", "refs/heads"])
    }

    func testDeleteForcesAndResetMovesTheBranch() async throws {
        let runner = FakeRunner()
        let branches = GitBranches(runner: runner)
        try await branches.delete("test", projectPath: path)
        try await branches.reset("test", to: "main", projectPath: path)
        XCTAssertEqual(runner.calls, [
            ["git"] + HostGit.arguments(in: path, ["branch", "-D", "test"]),
            ["git"] + HostGit.arguments(in: path, ["branch", "--force", "test", "main"]),
        ])
    }

    func testDeleteThrowsWhenGitRefuses() async {
        let runner = FakeRunner()
        runner.on(["git"], status: 1, errorOutput: "error: cannot delete branch 'main'")
        do {
            try await GitBranches(runner: runner).delete("main", projectPath: path)
            XCTFail("expected an error")
        } catch {}
    }
}
