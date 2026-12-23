import XCTest
@testable import WorkspaceCore

final class MainSyncTests: XCTestCase {
    private let target = Sample.worktree("project1-feature1", project: "project1")

    private func git(_ command: [String]) -> [String] {
        ["git"] + HostGit.arguments(in: target.path, command)
    }

    func testPossibleActionsDependOnChangesAndOwnCommits() {
        func possible(ahead: Int, behind: Int, changedFiles: [String] = []) -> [MainSyncAction] {
            let status = MainStatus(main: "origin/main", sync: BranchSync(ahead: ahead, behind: behind), changedFiles: changedFiles)
            return MainSyncAction.allCases.filter { status.blocker(for: $0) == nil }
        }
        XCTAssertEqual(possible(ahead: 0, behind: 3), [.update, .reset, .resetAndClean])
        XCTAssertEqual(possible(ahead: 2, behind: 3), [.rebase, .merge, .reset, .resetAndClean])
        XCTAssertEqual(possible(ahead: 2, behind: 0), [.reset, .resetAndClean])
        XCTAssertEqual(possible(ahead: 2, behind: 3, changedFiles: ["README.md"]), [.reset, .resetAndClean])
        XCTAssertEqual(possible(ahead: 0, behind: 0), [])
    }

    func testTitlesNameTheMainBranch() {
        XCTAssertEqual(MainSyncAction.allCases.map { $0.title(main: "origin/main") },
                       ["Update to origin/main", "Rebase on origin/main", "Merge origin/main", "Reset to origin/main…",
                        "Reset and Delete Ignored Files"])
    }

    func testStatusComparesWithTheDefaultBranchOfOrigin() async {
        let runner = FakeRunner()
        runner.on(git(["symbolic-ref"]), output: "origin/trunk\n")
        runner.on(git(["rev-list"]), output: "1\t4\n")
        runner.on(git(["status"]), output: " M README.md\n?? notes.txt\n")
        let status = await GitSync(runner: runner).mainStatus(of: target)
        XCTAssertEqual(status, MainStatus(main: "origin/trunk", sync: BranchSync(ahead: 1, behind: 4),
                                          changedFiles: ["README.md", "notes.txt"]))
        XCTAssertTrue(runner.calls.contains(git(["rev-list", "--left-right", "--count", "HEAD...origin/trunk"])))
    }

    func testStatusUsesOriginMainWithoutOriginHead() async {
        let runner = FakeRunner()
        runner.on(git(["symbolic-ref"]), status: 128, errorOutput: "fatal: ref refs/remotes/origin/HEAD is not a symbolic ref")
        runner.on(git(["rev-list"]), output: "0\t0\n")
        let status = await GitSync(runner: runner).mainStatus(of: target)
        XCTAssertEqual(status?.main, "origin/main")
    }

    func testStoppedRebaseIsUndone() async {
        let runner = FakeRunner()
        runner.on(git(["rebase", "origin/main"]), status: 1, errorOutput: "CONFLICT (content): Merge conflict in README.md")
        do {
            try await GitSync(runner: runner).sync(target, with: "origin/main", .rebase)
            XCTFail("expected an error")
        } catch {
            XCTAssertTrue(error.localizedDescription.contains("CONFLICT"))
        }
        XCTAssertEqual(runner.calls, [git(["rebase", "origin/main"]), git(["rebase", "--abort"])])
    }

    func testResetAlsoRemovesNewFiles() async throws {
        let runner = FakeRunner()
        try await GitSync(runner: runner).sync(target, with: "origin/main", .reset)
        XCTAssertEqual(runner.calls, [git(["reset", "--hard", "origin/main"]), git(["clean", "-fd"])])
    }

    func testResetAndCleanAlsoRemovesIgnoredFiles() async throws {
        let runner = FakeRunner()
        try await GitSync(runner: runner).sync(target, with: "origin/main", .resetAndClean)
        XCTAssertEqual(runner.calls, [git(["reset", "--hard", "origin/main"]), git(["clean", "-dxf"])])
    }
}
