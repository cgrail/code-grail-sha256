import XCTest
@testable import WorkspaceCore

final class HomeContentTests: XCTestCase {
    private let path = "/ws/project1"
    private var project: Project {
        Project(name: "project1", path: path,
                mainCheckout: EditorTarget(path: path, name: "project1", branch: "main", kind: .mainCheckout, projectPath: path),
                worktrees: [])
    }

    private var old: HomeContent {
        var content = HomeContent()
        content.projects = [project]
        content.commits = [path: [Commit(hash: "abc", shortHash: "a", author: "Ann", date: Date(timeIntervalSince1970: 1),
                                         subject: "Old", refs: [])]]
        content.changes = [pullRequest(path), pullRequest("/ws/gone")]
        content.repositories = [GitHubRepository(name: "kigo", nameWithOwner: "me/kigo")]
        content.disk = WorkspaceDiskUsage(projects: [path: ProjectDiskUsage(folders: 5, volumes: [path: 3])],
                                          unusedVolumes: ["ww-gone-data": 2])
        content.disk?.imageBytes = 7
        return content
    }

    private func pullRequest(_ path: String) -> RecentChange {
        RecentChange(projectPath: path, title: "Add login", date: Date(timeIntervalSince1970: 2),
                     kind: .pullRequest(number: 1, url: URL(string: "https://github.com/me/project1/pull/1")!))
    }

    func testListsStayAfterARestart() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".json")
        defer { try? FileManager.default.removeItem(at: url) }
        try old.save(to: url)
        XCTAssertEqual(HomeContent.load(from: url), old)
        XCTAssertEqual(HomeContent.load(from: url.appendingPathExtension("missing")), HomeContent())
    }

    func testAnAnswerOfGitHubReplacesTheOldLists() async {
        let runner = FakeRunner()
        runner.on(["gh", "api", "user"], output: "me\tMe\n")
        runner.on(["gh"], output: "[]")
        let content = await HomeFeed(runner: runner).content(of: [project], old: old)
        XCTAssertEqual(content.repositories, [])
        XCTAssertEqual(content.gitHubOwners?.first, "me")
        XCTAssertEqual(content.changes, [])
        XCTAssertEqual(content.commits, [path: []])
        XCTAssertEqual(content.disk, old.disk)
    }

    func testWithoutAnAnswerOfGitHubItsOldListsStay() async {
        let runner = FakeRunner()
        runner.on(["gh"], status: 1)
        let content = await HomeFeed(runner: runner).content(of: [project], old: old)
        XCTAssertEqual(content.repositories, old.repositories)
        // The pull request of the project that is gone goes.
        XCTAssertEqual(content.changes, [pullRequest(path)])
    }
}
