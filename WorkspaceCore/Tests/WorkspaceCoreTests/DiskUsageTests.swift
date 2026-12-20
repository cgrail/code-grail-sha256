import XCTest
@testable import WorkspaceCore

final class DiskUsageTests: XCTestCase {
    private let worktree = Sample.worktree("project1-login", project: "project1")
    private var project: Project { Sample.project("project1", worktrees: [worktree]) }

    func testAddsTheFoldersAndFindsTheVolumesOfGoneFolders() async {
        let runner = FakeRunner()
        let volume = ContainerSpec.dataVolumeName(for: worktree)
        runner.on(["container", "volume", "list"], output: """
            [{"configuration":{"name":"\(volume)","source":"/v/a.img","sizeInBytes":1}},
             {"configuration":{"name":"ww-gone-123-data","source":"/v/gone.img","sizeInBytes":1}},
             {"configuration":{"name":"ww-vscode-extensions","source":"/v/ext.img","sizeInBytes":1}}]
            """)
        runner.on(["du"], status: 1, output: "10\t\(Sample.root)/project1\n5\t\(worktree.path)\n3\t/v/a.img\n2\t/v/gone.img\n")

        let usage = await DiskUsage(runner: runner).usage(of: [project])

        XCTAssertEqual(usage, WorkspaceDiskUsage(
            projects: [project.path: ProjectDiskUsage(folders: 15 * 1024, volumes: [worktree.path: 3 * 1024])],
            unusedVolumes: ["ww-gone-123-data": 2 * 1024]))
        XCTAssertEqual(usage.projects[project.path]?.volumesTotal, 3 * 1024)
        XCTAssertEqual(runner.calls.last, ["du", "-sk", Sample.root + "/project1", worktree.path, "/v/a.img", "/v/gone.img"])
    }

    func testWithoutTheContainerToolCountsOnlyTheFolders() async {
        let runner = FakeRunner()
        runner.on(["container"], status: 1)
        runner.on(["du"], output: "bad line\n7\t\(Sample.root)/project1\n")

        let usage = await DiskUsage(runner: runner).usage(of: [project])

        XCTAssertEqual(usage.projects[project.path], ProjectDiskUsage(folders: 7 * 1024, volumes: [:]))
        XCTAssertEqual(usage.unusedVolumes, [:])
    }

    func testOnlyTheVolumesOfStoppedContainersCanGo() {
        let usage = ProjectDiskUsage(folders: 0, volumes: [project.path: 1, worktree.path: 1])

        XCTAssertEqual(usage.deletableVolumes(of: project, running: [project.path]), [ContainerSpec.dataVolumeName(for: worktree)])
        XCTAssertEqual(ProjectDiskUsage(folders: 0, volumes: [:]).deletableVolumes(of: project, running: []), [])
    }

    func testCollectsTheGarbageOfTheProjectWithoutItsHooks() async throws {
        let runner = FakeRunner()

        try await DiskUsage(runner: runner).collectGarbage(in: project)

        XCTAssertEqual(runner.calls, [["git"] + HostGit.arguments(in: project.path, ["gc", "--quiet"])])
    }

    func testDeletesTheVolumes() async throws {
        let runner = FakeRunner()
        let usage = DiskUsage(runner: runner)

        try await usage.deleteVolumes(named: [])
        try await usage.deleteVolumes(named: ["ww-a-data", "ww-b-data"])

        XCTAssertEqual(runner.calls, [["container", "volume", "delete", "ww-a-data", "ww-b-data"]])
    }
}
