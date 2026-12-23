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

    func testReadsTheRepositoryOfATypedAddress() throws {
        let kernel = "https://git.kernel.org/pub/scm/linux/kernel/git/torvalds/linux.git"
        for address in [kernel, "https://git.kernel.org", "https://git.kernel.org/", " \(kernel)/\n", kernel + "/tree/Makefile?h=v6.1#n1"] {
            let repository = try XCTUnwrap(RepositoryLink(address: address)?.repository, address)
            XCTAssertEqual(repository.name, "linux")
            XCTAssertEqual(repository.nameWithOwner, "git.kernel.org/pub/scm/linux/kernel/git/torvalds/linux")
            XCTAssertEqual(repository.address, kernel)
        }
        for address in ["https://github.com/ggml-org/llama.cpp", "https://www.github.com/ggml-org/llama.cpp.git",
                        "https://github.com/ggml-org/llama.cpp/tree/master/docs"] {
            XCTAssertEqual(RepositoryLink(address: address)?.repository,
                           GitHubRepository(name: "llama.cpp", nameWithOwner: "ggml-org/llama.cpp"), address)
        }
        for other in ["", "llama.cpp", "https://gitlab.com", "https://github.com/ggml-org", "http://example.org/a.git",
                      "file:///etc/a.git", "ext::sh -c id", "https://me:secret@example.org/a.git",
                      "https://example.org/a/..", "https://example.org/a/.git"] {
            XCTAssertNil(RepositoryLink(address: other), other)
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
