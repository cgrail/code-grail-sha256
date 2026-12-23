import XCTest
@testable import WorkspaceCore

/// The stop of containers, and the delete of their data.
final class ContainerStopTests: XCTestCase {
    func testStopRemovesTheContainer() async {
        let runner = FakeRunner()
        await ContainerManager(runner: runner).stop(containerName: "ww-x")
        XCTAssertEqual(runner.calls, [["container", "stop", "--signal", "SIGINT", "ww-x"], ["container", "delete", "--force", "ww-x"]])
    }

    func testDeleteDataDeletesOnlyAnExistingVolume() async throws {
        let target = Sample.worktree("a", project: "app")
        let volume = ContainerSpec.dataVolumeName(for: target)
        let list = ["container", "volume", "list", "--format", "json"]

        let empty = FakeRunner()
        empty.on(["container", "volume", "list"], output: "[]")
        try await ContainerManager(runner: empty).deleteData(of: target)
        XCTAssertEqual(empty.calls, [list])

        let runner = FakeRunner()
        runner.on(["container", "volume", "list"], output: #"[{"name":"\#(volume)"}]"#)
        try await ContainerManager(runner: runner).deleteData(of: target)
        XCTAssertEqual(runner.calls, [list, ["container", "volume", "delete", volume]])
    }

    func testStopAllAlsoFindsStoppedContainers() async {
        let runner = FakeRunner()
        await ContainerManager(runner: runner).stopAll()
        XCTAssertEqual(runner.calls.first, ["container", "list", "--all", "--format", "json"])
    }

    func testStopAllStopsEachEditor() async {
        let runner = FakeRunner()
        runner.on(["container", "list"], output: #"[{"id":"ww-a-111111"},{"id":"ww-b-222222"},{"id":"ww-b-222222-data"}]"#)
        await ContainerManager(runner: runner).stopAll()
        let stopped = Set(runner.calls.filter { $0.count > 1 && $0[1] == "stop" }.map { $0.last! })
        XCTAssertEqual(stopped, ["ww-a-111111", "ww-b-222222"])
    }

    func testStopAllRemovesOnlyEditorContainers() async {
        let runner = FakeRunner()
        runner.on(["container", "list"], output: """
        [{"configuration":{"id":"ww-project1-main-abc123","mounts":[{"source":"ww-project1-main-abc123-data"}]}},
         {"configuration":{"id":"postgres"}},
         {"configuration":{"id":"ww-project2-x-def456"}}]
        """)
        await ContainerManager(runner: runner).stopAll()
        let stopped = runner.calls.filter { $0.starts(with: ["container", "delete"]) }.map { $0[3] }
        // The containers stop at the same time, so the order of the calls changes.
        XCTAssertEqual(Set(stopped), ["ww-project1-main-abc123", "ww-project2-x-def456"])
        XCTAssertEqual(stopped.count, 2)
    }

    func testStopAllDoesNothingWhenListFails() async {
        let runner = FakeRunner()
        runner.on(["container", "list"], status: 1)
        await ContainerManager(runner: runner).stopAll()
        XCTAssertEqual(runner.calls.count, 1)
    }
}
