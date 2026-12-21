import XCTest
@testable import WorkspaceCore

final class VMStatsTests: XCTestCase {
    func testStatsComeFromTheGuestAgent() async {
        let runner = FakeRunner()
        runner.on(["tart", "exec", "cg-a"], output: "1.5\n8589934592\n2147483648\n300 \n200\n")
        let stats = await TartVM(runner: runner).stats(name: "cg-a")
        XCTAssertEqual(stats, ContainerStats(cpu: 1.5, memoryBytes: 2_147_483_648, memoryLimitBytes: 8_589_934_592,
                                             receivedBytes: 300, sentBytes: 200))
        XCTAssertEqual(runner.calls, [["tart", "exec", "cg-a", "/bin/sh", "-c", TartVM.statsScript]])
        XCTAssertNil(TartVM.parseStats("no agent"))
    }

    func testAVMThatDoesNotAnswerHasNoStats() async {
        let runner = FakeRunner()
        runner.on(["tart", "exec"], status: 1)
        let stats = await TartVM(runner: runner).stats(name: "cg-a")
        XCTAssertNil(stats)
    }

    /// The guest is macOS, so the script must give five numbers on this Mac too.
    func testStatsScriptRunsOnMacOS() throws {
        let process = Process()
        let pipe = Pipe()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = ["-c", TartVM.statsScript]
        process.standardOutput = pipe
        try process.run()
        let output = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        process.waitUntilExit()
        let stats = try XCTUnwrap(TartVM.parseStats(output), output)
        XCTAssertGreaterThan(stats.memoryLimitBytes, stats.memoryBytes)
        XCTAssertGreaterThan(stats.memoryBytes, 0)
    }

    func testDiskSizesComeFromTheListOfTart() async {
        let runner = FakeRunner()
        runner.on(["tart", "list"], output: #"[{"Name":"cg-a","Running":true,"Size":39,"Disk":50}]"#)
        let disk = await TartVM(runner: runner).disk(name: "cg-a")
        XCTAssertEqual(disk, VMDisk(usedBytes: 39_000_000_000, sizeBytes: 50_000_000_000))
        let missing = await TartVM(runner: runner).disk(name: "cg-b")
        XCTAssertNil(missing)
    }
}

final class VMImageCacheTests: XCTestCase {
    func testTheImagesCountOnceAndNotTheirTags() async {
        let runner = FakeRunner()
        runner.on(["tart", "list", "--source", "oci"], output: #"""
            [{"Name":"ghcr.io/cirruslabs/macos-golden-gate-base:latest","Size":40},
             {"Name":"ghcr.io/cirruslabs/macos-golden-gate-base@sha256:c0d3","Size":40}]
            """#)
        let bytes = await TartVM(runner: runner).imageCacheBytes()
        XCTAssertEqual(bytes, 40_000_000_000)
        let missing = await TartVM(runner: FakeRunner()).imageCacheBytes()
        XCTAssertNil(missing)
    }

    func testDeleteRemovesAllDownloadedImages() async throws {
        let runner = FakeRunner()
        try await TartVM(runner: runner).deleteImageCache()
        XCTAssertEqual(runner.calls, [["tart", "prune", "--entries", "caches", "--space-budget", "0"]])
        runner.on(["tart", "prune"], status: 1)
        do {
            try await TartVM(runner: runner).deleteImageCache()
            XCTFail("A failed prune must throw.")
        } catch {}
    }
}
