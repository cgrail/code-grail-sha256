import XCTest
@testable import WorkspaceCore

final class DiskUsageTests: XCTestCase {
    private let worktree = Sample.worktree("project1-login", project: "project1")
    private var project: Project { Sample.project("project1", worktrees: [worktree]) }

    func testAddsTheFoldersAndGivesTheVolumeOfEachTarget() async {
        let runner = FakeRunner()
        let volume = ContainerSpec.dataVolumeName(for: worktree)
        runner.on(["container", "volume", "list"], output: """
            [{"configuration":{"name":"\(volume)","source":"/v/\(volume)/volume.img","sizeInBytes":1}},
             {"configuration":{"name":"other-data","source":"/v/other/volume.img","sizeInBytes":1}}]
            """)
        runner.on(["du"], status: 1, output: "10\t\(Sample.root)/project1\n5\t\(worktree.path)\n3\t/v/\(volume)/volume.img\n")

        let usage = await DiskUsage(runner: runner).usage(of: project)

        XCTAssertEqual(usage, ProjectDiskUsage(folders: 15 * 1024, volumes: [worktree.path: 3 * 1024]))
        XCTAssertEqual(usage.volumesTotal, 3 * 1024)
        XCTAssertEqual(runner.calls.last, ["du", "-sk", Sample.root + "/project1", worktree.path, "/v/\(volume)/volume.img"])
    }

    func testWithoutTheContainerToolCountsOnlyTheFolders() async {
        let runner = FakeRunner()
        runner.on(["container"], status: 1)
        runner.on(["du"], output: "bad line\n7\t\(Sample.root)/project1\n")

        let usage = await DiskUsage(runner: runner).usage(of: project)

        XCTAssertEqual(usage, ProjectDiskUsage(folders: 7 * 1024, volumes: [:]))
    }

    func testOnlyTheVolumesOfStoppedContainersCanGo() {
        let usage = ProjectDiskUsage(folders: 0, volumes: [project.path: 1, worktree.path: 1])

        XCTAssertEqual(usage.deletableTargets(of: project, running: [project.path]), [worktree])
        XCTAssertEqual(ProjectDiskUsage(folders: 0, volumes: [:]).deletableTargets(of: project, running: []), [])
    }

    func testDeletesTheVolumesOfTheTargets() async throws {
        let runner = FakeRunner()
        let usage = DiskUsage(runner: runner)

        try await usage.deleteVolumes(of: [])
        try await usage.deleteVolumes(of: [worktree])

        XCTAssertEqual(runner.calls, [["container", "volume", "delete", ContainerSpec.dataVolumeName(for: worktree)]])
    }
}
