import XCTest
@testable import WorkspaceCore

final class RepositoryLinkTests: XCTestCase {
    func testReadsTheRepositoryAndTheBranchOfAGitHubDesktopLink() throws {
        let link = try XCTUnwrap(RepositoryLink(URL(string: "x-github-client://openRepo/https://github.com/cgrail/3d-models?branch=main")!))
        XCTAssertEqual(link.repository.nameWithOwner, "cgrail/3d-models")
        XCTAssertEqual(link.repository.name, "3d-models")
        XCTAssertEqual(link.branch, "main")
        XCTAssertEqual(RepositoryLink(URL(string: "x-github-client://openRepo/https://github.com/a/b.git")!)?.repository.name, "b")
        for other in ["https://github.com/a/b", "x-github-client://openRepo/https://evil.example/a/b",
                      "x-github-client://openRepo/https://github.com/a/b/c", "x-github-client://openRepo/https://github.com/a/..",
                      "x-github-client://openRepo/http://github.com/a/b"] {
            XCTAssertNil(RepositoryLink(URL(string: other)!), other)
        }
    }

    func testSelectsTheFolderOfTheBranchElseTheProjectElseNothing() throws {
        let worktree = Sample.worktree("app-fix", project: "app", branch: "fix")
        let project = Sample.project("app", worktrees: [worktree])
        let snapshot = WorkspaceSnapshot(rootPath: (project.path as NSString).deletingLastPathComponent, projects: [project])
        func selection(_ link: String) -> String? { RepositoryLink(URL(string: link)!)?.selection(in: snapshot) }
        XCTAssertEqual(selection("x-github-client://openRepo/https://github.com/o/app?branch=\(worktree.branch!)"), worktree.path)
        XCTAssertEqual(selection("x-github-client://openRepo/https://github.com/o/app?branch=other"),
                       WorkspaceSnapshot.selection(ofProject: project.path))
        XCTAssertNil(selection("x-github-client://openRepo/https://github.com/o/new"))
    }
}
