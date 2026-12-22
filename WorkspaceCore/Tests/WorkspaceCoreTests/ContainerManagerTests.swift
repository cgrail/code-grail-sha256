import XCTest
@testable import WorkspaceCore

final class ContainerManagerTests: XCTestCase {
    private var buildFolder: URL!

    override func setUp() {
        buildFolder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: buildFolder)
    }

    private func manager(_ runner: FakeRunner) -> ContainerManager {
        ContainerManager(runner: runner, buildFolder: buildFolder,
                         sharedFolders: SharedFolders(root: buildFolder.appendingPathComponent("shared").path))
    }

    func testPrepareBuildsMissingImage() async throws {
        let runner = FakeRunner()
        runner.on(["container", "image", "list"], output: "[]")
        try await manager(runner).prepare(userID: 501)

        let calls = runner.calls
        XCTAssertEqual(calls.first, ["container", "system", "start", "--enable-kernel-install"])
        let build = try XCTUnwrap(calls.first { $0.count > 1 && $0[1] == "build" })
        XCTAssertTrue(build.contains("USER_UID=501"))
        XCTAssertTrue(build.contains(ContainerImage.standard.tag))

        let files = try FileManager.default.contentsOfDirectory(atPath: buildFolder.path)
        XCTAssertEqual(Set(files), Set(ImageFiles.all.keys).union(["shared"]))
    }

    func testPrepareCopiesTheOldVolumesIntoNewSharedFolders() async throws {
        let runner = FakeRunner()
        runner.on(["container", "image", "list"], output: #"[{"reference":"\#(ContainerImage.standard.tag)"}]"#)
        runner.on(["container", "volume", "list"], output: #"[{"name":"ww-claude"}]"#)
        runner.on(["container", "list"], output: #"[{"configuration":{"id":"ww-old-editor-123abc"}}]"#)
        let root = buildFolder.appendingPathComponent("shared")
        try FileManager.default.createDirectory(at: root.appendingPathComponent("vscode-cli"), withIntermediateDirectories: true)

        try await manager(runner).prepare(userID: 501)

        let calls = runner.calls
        // The old editor holds the volume, so it stops before the copy.
        let stop = try XCTUnwrap(calls.firstIndex(of: ["container", "stop", "--signal", "SIGINT", "ww-old-editor-123abc"]))
        let copy = try XCTUnwrap(calls.firstIndex { $0.contains("ww-claude:/from") })
        XCTAssertLessThan(stop, copy)
        XCTAssertEqual(Array(calls[copy].suffix(4)), [ContainerImage.standard.tag, "-R", "/from/.", "/to/"])
        XCTAssertTrue(calls[copy].contains(root.path + "/claude.partial:/to"))
        XCTAssertEqual(calls.filter { $0.contains("--entrypoint") }.count, 1)
        let folders = try FileManager.default.contentsOfDirectory(atPath: root.path)
        XCTAssertEqual(Set(folders), ["vscode-cli", "vscode-extensions", "claude"])
    }

    func testFailedCopyLeavesNoSharedFolder() async throws {
        let runner = FakeRunner()
        runner.on(["container", "image", "list"], output: #"[{"reference":"\#(ContainerImage.standard.tag)"}]"#)
        runner.on(["container", "volume", "list"], output: #"[{"name":"ww-vscode-cli"}]"#)
        runner.on(["container", "run", "--rm"], status: 1, errorOutput: "storage device attachment is invalid")

        do {
            try await manager(runner).prepare(userID: 501)
            XCTFail("Expected an error")
        } catch {
            XCTAssertTrue(error.localizedDescription.contains("storage device attachment is invalid"))
        }
        let cli = buildFolder.appendingPathComponent("shared/vscode-cli").path
        XCTAssertFalse(FileManager.default.fileExists(atPath: cli))
    }

    func testPrepareSkipsBuildWhenImageExistsAndRunsOnce() async throws {
        let runner = FakeRunner()
        runner.on(["container", "image", "list"], output: #"[{"reference":"\#(ContainerImage.standard.tag)"}]"#)
        let subject = manager(runner)
        try await subject.prepare(userID: 501)
        try await subject.prepare(userID: 501)

        XCTAssertFalse(runner.calls.contains { $0.count > 1 && $0[1] == "build" })
        XCTAssertEqual(runner.calls.filter { $0.starts(with: ["container", "system", "start"]) }.count, 1)
    }

    func testEachLinuxSystemGetsItsOwnImage() async throws {
        let runner = FakeRunner()
        runner.on(["container", "image", "list"], output: #"[{"reference":"\#(ContainerImage.standard.tag)"}]"#)
        let subject = manager(runner)
        let ubuntu = ContainerImage(system: .ubuntu2404)
        async let first: Void = subject.prepare(userID: 501)
        async let second: Void = subject.prepare(ubuntu, userID: 501)
        _ = try await (first, second)

        let builds = runner.calls.filter { $0.count > 1 && $0[1] == "build" }
        XCTAssertEqual(builds.count, 1)
        XCTAssertTrue(builds[0].contains(ubuntu.tag))
        XCTAssertTrue(builds[0].contains("BASE_IMAGE=ubuntu:24.04"))
        let spec = ContainerSpec(target: Sample.worktree("a", project: "p"), settings: .defaults, image: ubuntu,
                                 hostPort: 1, token: "t", gitIdentity: nil)
        XCTAssertEqual(spec.runArguments.last, ubuntu.tag)
    }

    func testOnlyImagesOfTheAppWithoutAFolderOrAContainerAreUnused() async throws {
        let runner = FakeRunner()
        let used = ContainerImage.standard, old = ContainerImage(system: .ubuntu2604)
        let names = ["code-grail:15", "code-grail:16", "code-grail:29", "worktree-workspace:3", used.tag, old.tag,
                     "node:22-bookworm-slim", "code-grail:mine", "code-grail-other:1"]
        let images = names.map { name in
            // The images 15 and 16 are the same.
            #"{"id":"\#(name == "code-grail:16" ? "code-grail:15" : name)","configuration":{"name":"docker.io/library/\#(name)"},"variants":[{"size":10}]}"#
        }
        runner.on(["container", "image", "list"], output: "[" + images.joined(separator: ",") + "]")
        runner.on(["container", "list"], output: #"[{"configuration":{"image":{"reference":"docker.io/library/code-grail:29"}}}]"#)
        let subject = manager(runner)
        try await subject.prepare(old, userID: 501)

        let unused = try await subject.unusedImages(used: [used])
        XCTAssertEqual(unused, UnusedImages(tags: ["code-grail:15", "code-grail:16", "worktree-workspace:3", old.tag], bytes: 30))
        try await subject.deleteUnusedImages(used: [used])
        XCTAssertEqual(runner.calls.last, ["container", "image", "delete"] + unused.tags)

        // The next start with a deleted image looks for it again.
        let starts = runner.calls.filter { $0.contains("start") }.count
        try await subject.prepare(old, userID: 501)
        XCTAssertEqual(runner.calls.filter { $0.contains("start") }.count, starts + 1)
    }

    func testNoImageGoesWhenTheContainersAreUnknown() async {
        let runner = FakeRunner()
        runner.on(["container", "list"], status: 1)
        do {
            try await manager(runner).deleteUnusedImages(used: [])
            XCTFail("Expected an error")
        } catch {
            XCTAssertFalse(runner.calls.contains { $0.contains("delete") })
        }
    }

    func testPrepareFailsWhenSystemDoesNotStart() async {
        let runner = FakeRunner()
        runner.on(["container", "system"], status: 1, errorOutput: "not installed")
        do {
            try await manager(runner).prepare(userID: 501)
            XCTFail("Expected an error")
        } catch {
            XCTAssertTrue(error.localizedDescription.contains("not installed"))
        }
    }

    func testRebuildImageAlwaysBuilds() async throws {
        let runner = FakeRunner()
        try await manager(runner).rebuild([.standard], userID: 502)
        XCTAssertTrue(runner.calls.contains { $0.contains("USER_UID=502") })
    }

    func testStartRemovesOldContainerThenRuns() async throws {
        let runner = FakeRunner()
        let spec = ContainerSpec(target: Sample.worktree("project1-main", project: "project1"),
                                 settings: .defaults, hostPort: 1, token: "t", gitIdentity: nil)
        try await manager(runner).start(spec)

        let calls = runner.calls
        XCTAssertEqual(calls.first, ["container", "delete", "--force", spec.containerName])
        XCTAssertTrue(calls.contains(["container", "volume", "create", ContainerSpec.dataVolumeName(for: spec.target)]))
        XCTAssertEqual(calls.last, ["container"] + spec.runArguments)
    }

    func testStopRemovesTheContainer() async {
        let runner = FakeRunner()
        await manager(runner).stop(containerName: "ww-x")
        XCTAssertEqual(runner.calls, [["container", "stop", "--signal", "SIGINT", "ww-x"], ["container", "delete", "--force", "ww-x"]])
    }

    func testStopAllAlsoFindsStoppedContainers() async {
        let runner = FakeRunner()
        await manager(runner).stopAll()
        XCTAssertEqual(runner.calls.first, ["container", "list", "--all", "--format", "json"])
    }

    func testStopAllStopsEachEditor() async {
        let runner = FakeRunner()
        runner.on(["container", "list"], output: #"[{"id":"ww-a-111111"},{"id":"ww-b-222222"},{"id":"ww-b-222222-data"}]"#)
        await manager(runner).stopAll()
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
        await manager(runner).stopAll()
        let stopped = runner.calls.filter { $0.starts(with: ["container", "delete"]) }.map { $0[3] }
        // The containers stop at the same time, so the order of the calls changes.
        XCTAssertEqual(Set(stopped), ["ww-project1-main-abc123", "ww-project2-x-def456"])
        XCTAssertEqual(stopped.count, 2)
    }

    func testStopAllDoesNothingWhenListFails() async {
        let runner = FakeRunner()
        runner.on(["container", "list"], status: 1)
        await manager(runner).stopAll()
        XCTAssertEqual(runner.calls.count, 1)
    }

    func testGitIdentity() async {
        let runner = FakeRunner()
        runner.on(["git", "config", "--global", "user.name"], output: "Christian\n")
        runner.on(["git", "config", "--global", "user.email"], output: "c@example.com\n")
        let identity = await manager(runner).gitIdentity()
        XCTAssertEqual(identity, GitIdentity(name: "Christian", email: "c@example.com"))
    }

    func testGitIdentityMissing() async {
        let runner = FakeRunner()
        runner.on(["git", "config", "--global", "user.email"], status: 1)
        let identity = await manager(runner).gitIdentity()
        XCTAssertNil(identity)
    }

    func testMissingToolGivesInstallHelp() async {
        let runner = FakeRunner()
        runner.on(["container"], status: 127, errorOutput: "env: container: No such file or directory")

        do {
            try await manager(runner).prepare(userID: 501)
            XCTFail("Expected an error")
        } catch {
            XCTAssertEqual(error as? ContainerManagerError, .notInstalled)
            XCTAssertTrue(error.localizedDescription.contains("https://github.com/apple/container/releases"))
        }
    }

    func testFailedSystemStartKeepsTheErrorText() async {
        let runner = FakeRunner()
        runner.on(["container", "system", "start"], status: 1, errorOutput: "apiserver did not start")

        do {
            try await manager(runner).rebuild([.standard], userID: 501)
            XCTFail("Expected an error")
        } catch {
            XCTAssertEqual(error.localizedDescription, "container system start failed with status 1: apiserver did not start")
        }
    }

    func testPrepareReportsStepsAndBuildOutput() async throws {
        let runner = FakeRunner()
        runner.on(["container", "image", "list"], output: "[]")
        runner.on(["container", "build"], output: "#1 DONE\n")
        let (report, events) = eventRecorder()

        try await manager(runner).prepare(userID: 501, report: report)

        XCTAssertEqual(events().filter { if case .step = $0 { return true } else { return false } },
                       [.step(.services), .step(.image)])
        XCTAssertTrue(events().contains(.output("#1 DONE\n")))
        XCTAssertTrue(events().contains { event in
            if case .output(let text) = event { return text.hasPrefix("$ container build --progress plain") }
            return false
        })
    }

    func testSecondEditorWaitsForTheFirstPreparation() async throws {
        let runner = FakeRunner()
        runner.on(["container", "image", "list"], output: "[]")
        let subject = manager(runner)
        let (report, events) = eventRecorder()

        async let first: Void = subject.prepare(userID: 501)
        async let second: Void = subject.prepare(userID: 501, report: report)
        _ = try await (first, second)

        XCTAssertEqual(runner.calls.filter { $0.count > 1 && $0[1] == "build" }.count, 1)
        XCTAssertEqual(events().first, .step(.services))
    }

    func testLaterEditorDoesNotWaitForAFinishedPreparation() async throws {
        let runner = FakeRunner()
        let subject = manager(runner)
        let (report, events) = eventRecorder()

        try await subject.prepare(userID: 501)
        try await subject.prepare(userID: 501, report: report)

        XCTAssertEqual(events(), [.step(.services)])
    }

    func testFailedPreparationRunsAgainNextTime() async throws {
        let runner = FakeRunner()
        runner.on(["container", "system"], status: 1, errorOutput: "busy")
        let subject = manager(runner)
        do { try await subject.prepare(userID: 501) } catch {}
        do { try await subject.prepare(userID: 501) } catch {}
        XCTAssertEqual(runner.calls.filter { $0.starts(with: ["container", "system", "start"]) }.count, 2)
    }

    func testStartLogsTheRunCommandWithoutTokens() async throws {
        let runner = FakeRunner()
        let (report, events) = eventRecorder()

        try await manager(runner).start(Sample.spec, report: report)

        let commands = events().compactMap { event -> String? in
            if case .output(let text) = event, text.hasPrefix("$ container run") { return text }
            return nil
        }
        XCTAssertEqual(commands.count, 1)
        XCTAssertFalse(commands[0].contains("secret"))
        XCTAssertTrue(commands[0].contains("WW_TOKEN=***"))
        XCTAssertTrue(commands[0].contains("WW_GIT_TOKEN=***"))
        XCTAssertEqual(events().first, .step(.container))
    }

    func testFailedRunThrowsWithItsOutput() async {
        let runner = FakeRunner()
        runner.on(["container", "run"], status: 1, errorOutput: "port in use")
        do {
            try await manager(runner).start(Sample.spec)
            XCTFail("Expected an error")
        } catch {
            XCTAssertEqual(error.localizedDescription, "container run failed with status 1: port in use")
        }
    }
}
