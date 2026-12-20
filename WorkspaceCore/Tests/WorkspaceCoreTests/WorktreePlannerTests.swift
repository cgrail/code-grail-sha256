import XCTest
@testable import WorkspaceCore

final class WorktreePlannerTests: XCTestCase {
    private let project = Sample.project("project1")

    func testFolderNameReplacesSlashes() {
        XCTAssertEqual(WorktreePlanner.folderName(project: "project1", branch: "feature/login"), "project1-feature-login")
    }

    func testNewBranchFromBase() throws {
        let plan = try WorktreePlanner.plan(project: project, rootPath: Sample.root, branch: " feature1 ",
                                            createBranch: true, baseRef: "main", folderExists: { _ in false })
        XCTAssertEqual(plan.folderName, "project1-feature1")
        XCTAssertEqual(plan.path, Sample.root + "/worktrees/project1-feature1")
        XCTAssertEqual(plan.gitArguments, ["-C", project.path] + HostGit.safeOptions + ["worktree", "add", "-b", "feature1", plan.path, "main"])
    }

    func testNewBranchWithoutBaseUsesHead() throws {
        let plan = try WorktreePlanner.plan(project: project, rootPath: Sample.root, branch: "x",
                                            createBranch: true, baseRef: "", folderExists: { _ in false })
        XCTAssertEqual(plan.gitArguments.last, plan.path)
    }

    func testNewBranchErrorWhenNameExists() {
        XCTAssertEqual(WorktreePlanner.newBranchError(" test ", existing: ["main", "test"]), .branchExists("test"))
        XCTAssertNil(WorktreePlanner.newBranchError("feature1", existing: ["main", "test"]))
    }

    func testExistingBranch() throws {
        let plan = try WorktreePlanner.plan(project: project, rootPath: Sample.root, branch: "main",
                                            createBranch: false, baseRef: nil, folderExists: { _ in false })
        XCTAssertEqual(plan.gitArguments, ["-C", project.path] + HostGit.safeOptions + ["worktree", "add", plan.path, "main"])
    }

    func testRejectsEmptyInvalidAndExisting() {
        func attempt(_ branch: String, exists: Bool = false) -> WorktreePlanError? {
            do {
                _ = try WorktreePlanner.plan(project: project, rootPath: Sample.root, branch: branch,
                                             createBranch: true, baseRef: nil, folderExists: { _ in exists })
                return nil
            } catch {
                return error as? WorktreePlanError
            }
        }
        XCTAssertEqual(attempt("  "), .emptyBranch)
        XCTAssertEqual(attempt("a b"), .invalidBranch("a b"))
        XCTAssertEqual(attempt("x", exists: true), .folderExists(Sample.root + "/worktrees/project1-x"))
        XCTAssertNotNil(WorktreePlanError.emptyBranch.errorDescription)
        XCTAssertNotNil(WorktreePlanError.invalidBranch("a").errorDescription)
        XCTAssertNotNil(WorktreePlanError.folderExists("/p").errorDescription)
    }

    func testBranchRules() {
        for bad in ["-x", "/x", "x/", "x.lock", "x.", "a..b", "a~b", "a^b", "a:b", "a?b", "a*b", "a[b", "a\\b", "a@{b"] {
            XCTAssertFalse(WorktreePlanner.isValidBranch(bad), bad)
        }
        XCTAssertTrue(WorktreePlanner.isValidBranch("feature/new-login_2"))
    }

    func testRemoveArguments() {
        let target = Sample.worktree("project1-main", project: "project1")
        XCTAssertEqual(WorktreePlanner.removeArguments(for: target),
                       ["-C", Sample.root + "/project1"] + HostGit.safeOptions + ["worktree", "remove", target.path])
        XCTAssertEqual(WorktreePlanner.removeArguments(for: target, force: true).suffix(4),
                       ["worktree", "remove", "--force", target.path])
    }
}
