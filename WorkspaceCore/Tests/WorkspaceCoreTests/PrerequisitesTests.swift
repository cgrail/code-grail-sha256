import XCTest
@testable import WorkspaceCore

final class PrerequisitesTests: XCTestCase {
    private func check(_ setup: (FakeRunner) -> Void) async -> [Prerequisite.Item: Bool] {
        let runner = FakeRunner()
        runner.on(["git", "config"], output: "Value\n")
        setup(runner)
        let results = await PrerequisiteCheck(runner: runner).run()
        return Dictionary(uniqueKeysWithValues: results.map { ($0.item, $0.isMet) })
    }

    func testAllMet() async {
        let results = await check { _ in }
        XCTAssertEqual(results.count, Prerequisite.Item.allCases.count)
        XCTAssertTrue(results.values.allSatisfy { $0 })
    }

    func testMissingToolsAndIdentity() async {
        let results = await check { runner in
            runner.on(["container"], status: 127)
            runner.on(["git", "lfs"], status: 1)
            runner.on(["gh"], status: 127)
            runner.on(["tart"], status: 127)
        }
        XCTAssertEqual(results[.tart], false)
        XCTAssertEqual(results[.containerTool], false)
        XCTAssertEqual(results[.gitLFS], false)
        XCTAssertEqual(results[.gitHubCLI], false)
        XCTAssertEqual(results[.gitHubSignIn], false)
        XCTAssertEqual(results[.git], true)
    }

    func testSignInFailsWithoutAuthStatus() async {
        let results = await check { $0.on(["gh", "auth"], status: 1) }
        XCTAssertEqual(results[.gitHubCLI], true)
        XCTAssertEqual(results[.gitHubSignIn], false)
    }

    func testEmptyGitIdentityIsMissing() async {
        let runner = FakeRunner()
        let results = await PrerequisiteCheck(runner: runner).run()
        XCTAssertFalse(results.first { $0.item == .gitIdentity }!.isMet)
    }

    func testEachItemHasTextAndAWayToGetIt() {
        for item in Prerequisite.Item.allCases {
            let prerequisite = Prerequisite(item: item, isMet: false)
            XCTAssertFalse(prerequisite.title.isEmpty)
            XCTAssertFalse(prerequisite.help.isEmpty)
            XCTAssertTrue(prerequisite.setupCommand != nil || prerequisite.downloadURL != nil || item == .gitIdentity, "\(item)")
        }
        XCTAssertEqual(Prerequisite.Item.allCases.filter { Prerequisite(item: $0, isMet: false).isRequired },
                       [.git, .gitIdentity], "the app also works without containers")
        XCTAssertEqual(Prerequisite(item: .gitLFS, isMet: false).setupCommand, "brew install git-lfs")
        XCTAssertEqual(Prerequisite(item: .tart, isMet: false).setupCommand, "brew trust openai/tools; brew install openai/tools/tart")
        XCTAssertFalse(Prerequisite(item: .tart, isMet: false).isRequired)
    }
}
