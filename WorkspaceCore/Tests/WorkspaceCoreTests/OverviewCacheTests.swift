import XCTest
@testable import WorkspaceCore

final class OverviewCacheTests: XCTestCase {
    func testTheListsOfAFolderStayAfterARestartUntilTheFolderIsGone() throws {
        let project = Sample.project("app")
        var content = OverviewContent()
        content.commits = [Commit(hash: "abc", shortHash: "a", author: "Ann", date: Date(timeIntervalSince1970: 1), subject: "Old", refs: [])]
        content.files = [ChangedFile(status: "M", path: "a.txt", oldPath: nil)]
        content.mainStatus = MainStatus(main: "origin/main", sync: BranchSync(ahead: 1, behind: 2), changedFiles: ["a.txt"])
        content.branches = [LocalBranch(name: "main", date: Date(timeIntervalSince1970: 1), subject: "Old")]
        content.pullRequests = [PullRequest(number: 1, title: "Fix", createdAt: Date(timeIntervalSince1970: 1),
                                            url: URL(string: "https://github.com/a/b/pull/1")!, headRefName: "fix", author: .init(login: "ann"))]
        var cache = OverviewCache()
        cache[project.path] = content
        cache["/gone"] = content

        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".json")
        defer { try? FileManager.default.removeItem(at: url) }
        try cache.save(to: url)
        var loaded = OverviewCache.load(from: url)
        XCTAssertEqual(loaded, cache)
        loaded.keep([project])
        XCTAssertEqual(loaded[project.path], content)
        XCTAssertEqual(loaded["/gone"], OverviewContent())
        XCTAssertEqual(OverviewCache.load(from: url.appendingPathExtension("missing")), OverviewCache())
    }

    func testPullRequestsAreUnknownOnlyWhenGitHubDoesNotAnswer() async {
        let runner = FakeRunner()
        runner.on(["gh"], status: 1)
        let feed = HomeFeed(runner: runner)
        let local = await feed.openPullRequests(of: "/ws/app", limit: 3)
        XCTAssertEqual(local, [])
        runner.on(["git"], output: "https://github.com/a/b.git\n")
        let offline = await feed.openPullRequests(of: "/ws/app", limit: 3)
        XCTAssertNil(offline)
    }
}
