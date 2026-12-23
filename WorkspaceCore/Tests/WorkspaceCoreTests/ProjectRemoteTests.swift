import XCTest
@testable import WorkspaceCore

final class ProjectRemoteTests: XCTestCase {
    func testThePageAndTheOwnerOfARemote() throws {
        for (address, page, context) in [
            ("https://codeberg.org/Codeberg/Documentation\n", "https://codeberg.org/Codeberg/Documentation", "Codeberg on codeberg.org"),
            ("git@gitlab.com:group/sub/app.git", "https://gitlab.com/group/sub/app", "sub on gitlab.com"),
            ("git@github.com:ggml-org/llama.cpp.git", "https://github.com/ggml-org/llama.cpp", "ggml-org on github.com"),
            ("https://git.kernel.org/pub/scm/linux/kernel/git/torvalds/linux.git",
             "https://git.kernel.org/pub/scm/linux/kernel/git/torvalds/linux", "torvalds on git.kernel.org"),
            ("http://me@localhost:3000/me/app.git", "http://localhost:3000/me/app", "me on localhost"),
            ("https://dev.azure.com/me/x/_git/My%20App", "https://dev.azure.com/me/x/_git/My%20App", "x on dev.azure.com"),
            ("git://example.org/app.git", "https://example.org/app", "example.org"),
        ] {
            let remote = try XCTUnwrap(ProjectRemote(address: address), address)
            XCTAssertEqual(remote.url.absoluteString, page)
            XCTAssertEqual(remote.context(gitHubOwners: ["me"]), context)
        }
        XCTAssertNil(ProjectRemote(address: "/Users/me/app.git"))
        XCTAssertNil(ProjectRemote(address: ""))
    }

    func testOwnGitHubRepositoriesNeedNoContext() {
        XCTAssertNil(ProjectRemote(address: "https://github.com/Me/app")?.context(gitHubOwners: ["me", "my-org"]))
    }

    func testTheScanReadsTheRemote() async throws {
        let runner = FakeRunner()
        runner.on(["git"] + HostGit.arguments(in: "/ws/app", ["config"]), output: "https://codeberg.org/a/app\n")
        let folders = FakeFolders(subfolders: ["/ws": ["app"]], folders: ["/ws/app/.git"])
        let snapshot = try await WorkspaceScanner(runner: runner, folders: folders).scan(rootPath: "/ws")
        XCTAssertEqual(snapshot.projects.first?.remote?.host, "codeberg.org")
    }

    func testTheSummaryIsTheFirstParagraphOfTheReadme() {
        func summary(_ text: String, file: String = "README.md") -> String? {
            ProjectReadme.summary(in: "/p", read: { $0 == "/p/" + file ? text : nil })
        }
        XCTAssertEqual(summary("# App\n\n[![CI](a.svg)](b)\n\n<p>x</p>\n\n- a list\n\nThis is the [app](https://a.b)\nfor **all**.\n\nMore."),
                       "This is the app for all.")
        XCTAssertEqual(summary("Linux kernel\n============\n\nThe core of any system.\n", file: "README"), "The core of any system.")
        XCTAssertEqual(summary(String(repeating: "a", count: 400))?.count, 301)
        XCTAssertNil(summary("# App\n"))
        XCTAssertNil(summary("Text", file: "other.md"))
    }
}
