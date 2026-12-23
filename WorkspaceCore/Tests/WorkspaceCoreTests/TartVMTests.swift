import XCTest
@testable import WorkspaceCore

final class TartVMTests: XCTestCase {
    let target = Sample.worktree("app-a", project: "app")

    func testFirstStartClonesTheImageStartsTheVMAndVSCode() async throws {
        let runner = FakeRunner()
        runner.on(["tart", "list"], output: "[]")
        runner.on(["tart", "ip"], output: "192.168.64.5\n")
        let (report, events) = eventRecorder()

        let vm = TartVM(runner: runner)
        let ip = try await vm.boot(target, image: VMImage(version: .tahoe, edition: .xcode), cpus: 6, memoryGB: 8, hostOnly: true,
                                   tokenFolder: "/tok", logPath: "/log/a", report: report)
        try await vm.startEditor(target, proxy: nil, report: report)

        let name = TartVM.name(for: target)
        XCTAssertEqual(ip, "192.168.64.5")
        XCTAssertEqual(name, "cg-app-a-" + ContainerSpec.shortHash(target.path))
        let calls = runner.calls
        XCTAssertEqual(calls[1], ["tart", "clone", "ghcr.io/cirruslabs/macos-tahoe-xcode:latest", name])
        XCTAssertEqual(calls[2], ["tart", "set", name, "--cpu", "6", "--memory", "8192"])
        XCTAssertEqual(Array(calls[3].prefix(2)), ["/bin/sh", "-c"])
        XCTAssertEqual(calls[3][2], "tart run \(name) --no-graphics --dir=grail:/tok:ro --dir=folder0:\(target.path) "
                       + "--dir=folder1:\(target.gitDirectoryPath) --net-host >> /log/a 2>&1 < /dev/null &")
        XCTAssertEqual(calls[4], ["tart", "ip", "--wait", "300", name])
        XCTAssertEqual(Array(calls[5].prefix(5)), ["tart", "exec", name, "/bin/sh", "-c"])
        XCTAssertEqual(events().filter { if case .step = $0 { true } else { false } },
                       [.step(.services), .step(.image), .step(.container), .step(.editor)])
    }

    func testARunningVMOnlyStartsVSCodeAgain() async throws {
        let runner = FakeRunner()
        runner.on(["tart", "list"], output: #"[{"Name":"\#(TartVM.name(for: target))","Running":true,"Source":"local"}]"#)
        _ = try await TartVM(runner: runner).boot(target, cpus: 1, memoryGB: 1, hostOnly: false, logPath: "/log")
        XCTAssertEqual(runner.calls.map { $0[1] }, ["list", "ip"])
    }

    func testAStopDuringTheDownloadDoesNotStartTheVM() async {
        let runner = FakeRunner()
        runner.on(["tart", "list"], output: "[]")
        let start = Task { [target] in
            withUnsafeCurrentTask { $0?.cancel() }
            return try await TartVM(runner: runner).boot(target, cpus: 1, memoryGB: 1, hostOnly: false, logPath: "/log")
        }
        _ = await start.result
        XCTAssertEqual(runner.calls.map { $0[1] }, ["list", "clone"])
    }

    func testAStartWithoutTartSaysHowToInstallIt() async {
        let runner = FakeRunner()
        runner.on(["tart", "list"], status: 127)
        do {
            _ = try await TartVM(runner: runner).boot(target, cpus: 1, memoryGB: 1, hostOnly: false, logPath: "/log")
            XCTFail("The start must fail.")
        } catch {
            XCTAssertEqual(error as? TartError, .notInstalled)
            XCTAssertTrue(error.localizedDescription.contains("brew install openai/tools/tart"))
        }
    }

    func testSetupScriptLinksTheFoldersAndCannotEndItself() throws {
        let script = TartVM.setupScript(for: target)
        try assertShellSyntax(script)
        XCTAssertTrue(script.contains("sudo ln -s '/Volumes/My Shared Files/folder0' \(target.path)"))
        XCTAssertTrue(script.contains("sudo ln -s '/Volumes/My Shared Files/folder1' \(target.gitDirectoryPath)"))
        XCTAssertTrue(script.contains("--server-base-path /\(TartVM.name(for: target))"))
        XCTAssertFalse(script.contains(".code-grail/"), "pkill -f would match the script")
    }

    func testAVMOfAGroupLinksItsFolderAndTheFoldersOfItsMembers() throws {
        let project = Sample.project("api")
        let group = FolderGroup(name: "g", paths: [project.path]).target(root: "/groups", projects: [project])
        let script = TartVM.setupScript(for: group)
        try assertShellSyntax(script)
        XCTAssertTrue(script.contains("sudo ln -s '/Volumes/My Shared Files/folder0' /groups/g"))
        XCTAssertTrue(script.contains("sudo ln -s '/Volumes/My Shared Files/folder1' \(project.path)"), "the links of the group work")
    }

    func testSetupScriptWritesTheEditorSettingsWithoutTheRemovedOnes() throws {
        let script = TartVM.setupScript(for: target, editorSettings: EditorSettings.values(aiFeatures: true, appearance: .dark))
        try assertShellSyntax(script)
        XCTAssertTrue(script.contains(#"{"window.autoDetectColorScheme":true}"#))
        XCTAssertTrue(script.contains("/server/data/Machine/settings.json"))
    }

    func testSetupScriptSetsTheProxyOrRemovesIt() throws {
        let with = TartVM.setupScript(for: target, proxy: ("192.168.65.1", 4100))
        try assertShellSyntax(with)
        XCTAssertTrue(with.contains("https_proxy=http://192.168.65.1:4100"))
        XCTAssertTrue(with.contains(#"-setsecurewebproxy "$s" 192.168.65.1 4100"#))
        let without = TartVM.setupScript(for: target)
        XCTAssertTrue(without.contains("sudo rm -f /etc/code-grail-proxy.sh"))
        XCTAssertTrue(without.contains("-setsecurewebproxystate"))
    }

    func testTheMacHasTheFirstAddressOfTheVMNetwork() {
        XCTAssertEqual(TartVM.hostAddress(vmIP: "192.168.65.7"), "192.168.65.1")
        XCTAssertNil(TartVM.hostAddress(vmIP: "fe80::1"))
    }

    func testTheProxyAllowsTheHostsOfTheContainersAndTheEnvironment() {
        var settings = AppSettings.defaults
        settings.extraAllowedHosts = ["pypi.org"]
        let hosts = TartVM.allowedHosts(settings: settings) ?? []
        XCTAssertTrue(hosts.contains("api.anthropic.com"))
        XCTAssertTrue(hosts.contains("code.visualstudio.com"))
        XCTAssertTrue(hosts.contains("github.com"))
        XCTAssertTrue(hosts.contains("pypi.org"))
        XCTAssertFalse(hosts.contains { $0.hasPrefix("#") || $0.isEmpty })
        settings.firewallEnabled = false
        XCTAssertNil(TartVM.allowedHosts(settings: settings))
    }

    private func assertShellSyntax(_ script: String) throws {
        let check = Process()
        check.executableURL = URL(fileURLWithPath: "/bin/sh")
        check.arguments = ["-n", "-c", script]
        try check.run()
        check.waitUntilExit()
        XCTAssertEqual(check.terminationStatus, 0, script)
    }

    func testStopAllStopsOnlyTheRunningVMsOfTheApp() async {
        let runner = FakeRunner()
        runner.on(["tart", "list"], output: #"[{"Name":"cg-a","Running":true},{"Name":"cg-b","Running":false},{"Name":"other","Running":true}]"#)
        await TartVM(runner: runner).stopAll()
        XCTAssertEqual(runner.calls.dropFirst().map { $0 }, [["tart", "stop", "cg-a", "--timeout", "10"]])
        let isRunning = await TartVM(runner: runner).isRunning("cg-b")
        XCTAssertFalse(isRunning)
    }

    func testDeleteStopsAndDeletesOnlyTheVMsThatExist() async {
        let runner = FakeRunner()
        runner.on(["tart", "list"], output: #"[{"Name":"cg-a","Running":true}]"#)
        await TartVM(runner: runner).delete(names: ["cg-a", "cg-gone"])
        XCTAssertEqual(Array(runner.calls.dropFirst()), [["tart", "stop", "cg-a", "--timeout", "10"], ["tart", "delete", "cg-a"]])
    }

    func testScreenSharingOpensTheVMAtItsAddress() async {
        let runner = FakeRunner()
        runner.on(["tart", "ip", "cg-a"], output: "192.168.64.5\n")
        let ip = await TartVM(runner: runner).ip(name: "cg-a")
        XCTAssertEqual(ip, "192.168.64.5")
        XCTAssertEqual(TartVM.screenURL(ip: "192.168.64.5")?.absoluteString, "vnc://admin:admin@192.168.64.5")
        runner.on(["tart", "ip", "cg-b"], status: 1)
        let none = await TartVM(runner: runner).ip(name: "cg-b")
        XCTAssertNil(none)
    }

    func testImagesAreTheEditionsWithTheGuestAgent() {
        XCTAssertEqual(VMImage.all.map(\.reference), ["ghcr.io/cirruslabs/macos-golden-gate-base:latest",
                                                      "ghcr.io/cirruslabs/macos-golden-gate-xcode:latest",
                                                      "ghcr.io/cirruslabs/macos-tahoe-base:latest",
                                                      "ghcr.io/cirruslabs/macos-tahoe-xcode:latest"])
        XCTAssertEqual(VMImage.all.map(\.downloadGB), [34, 70, 27, 71])
        XCTAssertEqual(VMImage.standard.title, "macOS 27 Golden Gate with Homebrew")
        XCTAssertEqual(VMImage(reference: "ghcr.io/cirruslabs/macos-tahoe-xcode:latest").title, "macOS 26 Tahoe with Xcode")
        XCTAssertEqual(VMImage(reference: "unknown"), .standard)
        XCTAssertEqual(VMImage.standard.id, VMImage.standard.reference)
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
