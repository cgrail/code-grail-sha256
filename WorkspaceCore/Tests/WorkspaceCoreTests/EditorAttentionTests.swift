import XCTest
@testable import WorkspaceCore

final class EditorAttentionTests: XCTestCase {
    func testTheImageAndTheVMGetTheHooksOfClaudeCode() throws {
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(EditorAttention.managedSettings.utf8)) as? [String: Any])
        let hooks = try XCTUnwrap(json["hooks"] as? [String: [[String: Any]]])
        XCTAssertEqual(Set(hooks.keys), ["Notification", "Stop"])
        let command = (hooks["Stop"]?.first?["hooks"] as? [[String: String]])?.first?["command"]
        XCTAssertEqual(command, EditorAttention.hookCommand)

        XCTAssertEqual(ImageFiles.all["managed-settings.json"], EditorAttention.managedSettings)
        XCTAssertTrue(ImageFiles.containerfile.contains("COPY managed-settings.json /etc/claude-code/"))
        let script = TartVM.setupScript(for: Sample.worktree("a", project: "a"))
        XCTAssertTrue(script.contains("/Library/Application Support/ClaudeCode/managed-settings.json"))
    }

    func testOnlyClaudeOutsideTheTerminalWritesTheMarker() throws {
        defer { try? FileManager.default.removeItem(atPath: EditorAttention.markerPath) }
        try? FileManager.default.removeItem(atPath: EditorAttention.markerPath)
        XCTAssertEqual(try sh(EditorAttention.hookCommand, entrypoint: "cli"), "")
        XCTAssertFalse(FileManager.default.fileExists(atPath: EditorAttention.markerPath))
        _ = try sh(EditorAttention.hookCommand, entrypoint: "claude-vscode")
        XCTAssertFalse(try sh(EditorAttention.readScript, entrypoint: "").isEmpty)
        XCTAssertEqual(try sh(EditorAttention.readScript, entrypoint: ""), "", "a marker counts once")
    }

    func testTheAppReadsTheMarkerInTheContainerAndTheVM() async {
        let runner = FakeRunner()
        runner.on(["container", "exec", "ww-a"], output: "1766300000\n")
        runner.on(["tart", "exec", "cg-a"], output: "")
        runner.on(["container", "exec", "ww-b"], status: 1)
        let container = await EditorAttention.check(container: "ww-a", runner: runner)
        let vm = await EditorAttention.check(vm: "cg-a", runner: runner)
        let stopped = await EditorAttention.check(container: "ww-b", runner: runner)
        XCTAssertTrue(container)
        XCTAssertFalse(vm)
        XCTAssertFalse(stopped)
        XCTAssertEqual(runner.calls[0], ["container", "exec", "ww-a", "/bin/sh", "-c", EditorAttention.readScript])
    }

    private func sh(_ script: String, entrypoint: String) throws -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = ["-c", script]
        process.environment = ["CLAUDE_CODE_ENTRYPOINT": entrypoint, "PATH": "/usr/bin:/bin"]
        let pipe = Pipe()
        process.standardOutput = pipe
        try process.run()
        process.waitUntilExit()
        return String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
    }
}
