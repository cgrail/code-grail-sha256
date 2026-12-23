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
        for address in [kernel, "https://git.kernel.org", "https://git.kernel.org/", "git.kernel.org", " \(kernel)/\n", kernel + "/tree/Makefile?h=v6.1#n1"] {
            let repository = try XCTUnwrap(RepositoryLink(address: address)?.repository, address)
            XCTAssertEqual(repository.name, "linux")
            XCTAssertEqual(repository.nameWithOwner, "git.kernel.org/pub/scm/linux/kernel/git/torvalds/linux")
            XCTAssertEqual(repository.address, kernel)
        }
        for address in ["https://github.com/ggml-org/llama.cpp", "https://www.github.com/ggml-org/llama.cpp.git",
                        "https://github.com/ggml-org/llama.cpp/tree/master/docs", "github.com/ggml-org/llama.cpp",
                        "ggml-org/llama.cpp", "git@github.com:ggml-org/llama.cpp.git", "ssh://git@github.com/ggml-org/llama.cpp"] {
            XCTAssertEqual(RepositoryLink(address: address)?.repository,
                           GitHubRepository(name: "llama.cpp", nameWithOwner: "ggml-org/llama.cpp"), address)
        }
        for other in ["", "llama.cpp", "https://gitlab.com", "https://github.com/ggml-org", "https://github.com/-u/a",
                      "file:///etc/a.git", "ext::sh -c id", "https://me:secret@example.org/a.git",
                      "https://example.org/a/..", "https://example.org/a/.git"] {
            XCTAssertNil(RepositoryLink(address: other), other)
        }
    }

    func testReadsAddressesOfOtherHosts() throws {
        for (address, name, cloned) in [
            ("git@gitlab.com:group/sub/app.git", "app", "git@gitlab.com:group/sub/app.git"),
            ("ssh://me@example.org:2222/~me/app", "app", "ssh://me@example.org:2222/~me/app"),
            ("http://localhost:3000/me/app", "app", "http://localhost:3000/me/app"),
            ("git://example.org/app.git", "app", "git://example.org/app.git"),
            ("https://gitlab.com/group/sub/app/-/tree/main", "app", "https://gitlab.com/group/sub/app"),
            ("https://codeberg.org/me/app/src/branch/main", "app", "https://codeberg.org/me/app"),
            ("https://dev.azure.com/me/x/_git/My%20App", "My-App", "https://dev.azure.com/me/x/_git/My%20App"),
            ("https://example.org/libstdc++.git", "libstdc++", "https://example.org/libstdc++.git"),
        ] {
            let repository = try XCTUnwrap(RepositoryLink(address: address)?.repository, address)
            XCTAssertEqual(repository.name, name, address)
            XCTAssertEqual(repository.address, cloned)
        }
        let hidden = RepositoryLink(address: "https://github.com/me/.github")?.repository
        XCTAssertEqual(hidden, GitHubRepository(name: "github", nameWithOwner: "me/.github"))
    }

    func testARepositoryWithTheNameOfAnotherProjectGetsItsOwnFolder() async throws {
        let project = Sample.project("app")
        let snapshot = WorkspaceSnapshot(rootPath: (project.path as NSString).deletingLastPathComponent, projects: [project])
        let runner = FakeRunner()
        runner.on(["git"], output: "git@github.com:Me/app.git\n")
        func folder(_ address: String) async throws -> String {
            try await XCTUnwrap(RepositoryLink(address: address)).withFreeFolder(in: snapshot, runner: runner).repository.name
        }
        let same = try await folder("https://github.com/me/app")
        XCTAssertEqual(same, "app")
        let fork = try await folder("https://github.com/other/app")
        XCTAssertEqual(fork, "other-app")
        let new = try await folder("https://github.com/me/new")
        XCTAssertEqual(new, "new")
        let reserved = try await folder("https://github.com/me/worktrees")
        XCTAssertEqual(reserved, "me-worktrees")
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
