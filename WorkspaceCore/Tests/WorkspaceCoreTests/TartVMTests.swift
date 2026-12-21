import XCTest
@testable import WorkspaceCore

final class TartVMTests: XCTestCase {
    let target = Sample.worktree("app-a", project: "app")

    func testFirstStartClonesTheImageStartsTheVMAndVSCode() async throws {
        let runner = FakeRunner()
        runner.on(["tart", "list"], output: "[]")
        runner.on(["tart", "ip"], output: "192.168.64.5\n")
        let (report, events) = eventRecorder()

        let ip = try await TartVM(runner: runner).start(target, cpus: 6, memoryGB: 8, tokenFolder: "/tok", logPath: "/log/a", report: report)

        let name = TartVM.name(for: target)
        XCTAssertEqual(ip, "192.168.64.5")
        XCTAssertEqual(name, "cg-app-a-" + ContainerSpec.shortHash(target.path))
        let calls = runner.calls
        XCTAssertEqual(calls[1], ["tart", "clone", TartVM.image, name])
        XCTAssertEqual(calls[2], ["tart", "set", name, "--cpu", "6", "--memory", "8192"])
        XCTAssertEqual(Array(calls[3].prefix(2)), ["/bin/sh", "-c"])
        XCTAssertEqual(calls[3][2], "tart run \(name) --no-graphics --dir=grail:/tok:ro --dir=folder0:\(target.path) "
                       + "--dir=folder1:\(target.gitDirectoryPath) >> /log/a 2>&1 < /dev/null &")
        XCTAssertEqual(calls[4], ["tart", "ip", "--wait", "300", name])
        XCTAssertEqual(Array(calls[5].prefix(5)), ["tart", "exec", name, "/bin/sh", "-c"])
        XCTAssertEqual(events().filter { if case .step = $0 { true } else { false } },
                       [.step(.services), .step(.image), .step(.container), .step(.editor)])
    }

    func testARunningVMOnlyStartsVSCodeAgain() async throws {
        let runner = FakeRunner()
        runner.on(["tart", "list"], output: #"[{"Name":"\#(TartVM.name(for: target))","Running":true,"Source":"local"}]"#)
        _ = try await TartVM(runner: runner).start(target, cpus: 1, memoryGB: 1, logPath: "/log")
        XCTAssertEqual(runner.calls.map { $0[1] }, ["list", "ip", "exec"])
    }

    func testAStartWithoutTartSaysHowToInstallIt() async {
        let runner = FakeRunner()
        runner.on(["tart", "list"], status: 127)
        do {
            _ = try await TartVM(runner: runner).start(target, cpus: 1, memoryGB: 1, logPath: "/log")
            XCTFail("The start must fail.")
        } catch {
            XCTAssertEqual(error as? TartError, .notInstalled)
            XCTAssertTrue(error.localizedDescription.contains("brew install openai/tools/tart"))
        }
    }

    func testSetupScriptLinksTheFoldersAndCannotEndItself() throws {
        let script = TartVM.setupScript(for: target)
        let check = Process()
        check.executableURL = URL(fileURLWithPath: "/bin/sh")
        check.arguments = ["-n", "-c", script]
        try check.run()
        check.waitUntilExit()
        XCTAssertEqual(check.terminationStatus, 0, script)
        XCTAssertTrue(script.contains("sudo ln -s '/Volumes/My Shared Files/folder0' \(target.path)"))
        XCTAssertTrue(script.contains("sudo ln -s '/Volumes/My Shared Files/folder1' \(target.gitDirectoryPath)"))
        XCTAssertTrue(script.contains("--server-base-path /\(TartVM.name(for: target))"))
        XCTAssertFalse(script.contains(".code-grail/"), "pkill -f would match the script")
    }

    func testStopAllStopsOnlyTheRunningVMsOfTheApp() async {
        let runner = FakeRunner()
        runner.on(["tart", "list"], output: #"[{"Name":"cg-a","Running":true},{"Name":"cg-b","Running":false},{"Name":"other","Running":true}]"#)
        await TartVM(runner: runner).stopAll()
        XCTAssertEqual(runner.calls.dropFirst().map { $0 }, [["tart", "stop", "cg-a", "--timeout", "10"]])
        let isRunning = await TartVM(runner: runner).isRunning("cg-b")
        XCTAssertFalse(isRunning)
    }

    func testTokenFileIsOnlyForTheUser() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        try TartVM.writeToken("secret", folder: folder)
        let file = folder.appendingPathComponent("token").path
        XCTAssertEqual(try String(contentsOfFile: file, encoding: .utf8), "secret")
        XCTAssertEqual(try FileManager.default.attributesOfItem(atPath: file)[.posixPermissions] as? Int, 0o600)
    }

    func testVMShellOpensZshAsAdminInTheFolder() throws {
        let words = try shellWords(TerminalCommand.vmShell(for: target))
        XCTAssertEqual(Array(words.prefix(7)), ["/usr/bin/env", "PATH=\(HostSearchPath.value)", "tart", "exec", "-i", "-t", TartVM.name(for: target)])
        XCTAssertEqual(Array(words.suffix(4)), ["-c", #"cd "$1" && exec /bin/zsh -l"#, "sh", target.path])
        XCTAssertEqual(TerminalCommand.shell(.vm, for: target), TerminalCommand.vmShell(for: target))
    }
}
