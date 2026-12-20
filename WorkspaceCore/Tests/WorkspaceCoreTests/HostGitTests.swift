import XCTest
@testable import WorkspaceCore

final class HostGitTests: XCTestCase {
    private var folder: URL!

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: folder)
    }

    func testHookFromTheContainerDoesNotRunOnTheMac() throws {
        let (project, marker) = try projectWithHook()

        try git(HostGit.arguments(in: project, ["worktree", "add", "-q", "-b", "feature", folder.path + "/wt"]))

        XCTAssertTrue(FileManager.default.fileExists(atPath: folder.path + "/wt/.git"))
        XCTAssertFalse(FileManager.default.fileExists(atPath: marker))
    }

    func testHookDoesNotRunInTheMacShell() throws {
        let (project, marker) = try projectWithHook()

        try git(["-C", project, "checkout", "-q", "-b", "feature"], environment: HostGit.environment)

        XCTAssertFalse(FileManager.default.fileExists(atPath: marker))
    }

    private func projectWithHook() throws -> (project: String, marker: String) {
        let project = folder.appendingPathComponent("project").path
        let marker = folder.appendingPathComponent("hook-ran").path
        try git(["init", "-q", project])
        try git(["-C", project, "-c", "user.name=t", "-c", "user.email=t@example.com",
                 "commit", "-q", "--allow-empty", "-m", "start"])
        let hook = project + "/.git/hooks/post-checkout"
        try "#!/bin/sh\ntouch '\(marker)'\n".write(toFile: hook, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: hook)
        return (project, marker)
    }

    private func git(_ arguments: [String], environment: [String] = []) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = environment + ["git"] + arguments
        try process.run()
        process.waitUntilExit()
        XCTAssertEqual(process.terminationStatus, 0, arguments.joined(separator: " "))
    }
}
