import XCTest
@testable import WorkspaceCore

final class FiltersTests: XCTestCase {
    private func target(_ name: String, branch: String?) -> EditorTarget {
        EditorTarget(path: "/ws/" + name, name: name, branch: branch, kind: .worktree, projectPath: "/ws/app")
    }

    func testFindsTargetsByProjectFolderOrBranch() {
        let main = EditorTarget(path: "/ws/app", name: "app", branch: "main", kind: .mainCheckout, projectPath: "/ws/app")
        let login = target("app-login", branch: "feature/Login")
        let fix = target("app-fix", branch: nil)
        let project = Project(name: "app", path: "/ws/app", mainCheckout: main, worktrees: [login, fix])

        XCTAssertEqual(project.targets(matching: ""), [main, login, fix])
        XCTAssertEqual(project.targets(matching: "APP"), [main, login, fix])
        XCTAssertEqual(project.targets(matching: "login "), [login])
        XCTAssertEqual(project.targets(matching: "fix"), [fix])
        XCTAssertEqual(project.targets(matching: "main"), [main])
        XCTAssertEqual(project.targets(matching: "zzz"), [])
    }

    func testFindsCommitsByMessageOrIDStart() {
        let commit = Commit(hash: "abc123", shortHash: "abc123", author: "Ada", date: Date(), subject: "Fix the Café menu", refs: [])

        XCTAssertTrue(commit.matches(""))
        XCTAssertTrue(commit.matches("cafe"))
        XCTAssertTrue(commit.matches("ABC1"))
        XCTAssertFalse(commit.matches("123"))
        XCTAssertFalse(commit.matches("Ada"))
    }

    func testTheSidebarShowsTheNumberOfChangedFiles() {
        XCTAssertNil(WorkingChanges.badge(count: nil))
        XCTAssertNil(WorkingChanges.badge(count: 0))
        XCTAssertEqual(WorkingChanges.badge(count: 7), "7")
        XCTAssertEqual(WorkingChanges.badge(count: 100), "99+")
    }

    func testFindGoesToHistoryWhileGitShowsAndTheSidebarHasNoFocus() {
        XCTAssertEqual(FindTarget.of(sidebarFocused: false, shownView: .history), .history)
        XCTAssertEqual(FindTarget.of(sidebarFocused: true, shownView: .history), .sidebar)
        XCTAssertEqual(FindTarget.of(sidebarFocused: false, shownView: .overview), .sidebar)
        XCTAssertEqual(FindTarget.of(sidebarFocused: false, shownView: nil), .sidebar)
    }
}
