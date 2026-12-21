import XCTest
@testable import WorkspaceCore

final class LocalEditorTests: XCTestCase {
    func testServesOnlyOnTheMacWithTheTokenInAFile() {
        XCTAssertEqual(LocalEditor.serveArguments(port: 4000, tokenFile: "/s/token", dataPath: "/s/server"),
                       ["serve-web", "--host", "127.0.0.1", "--port", "4000", "--connection-token-file", "/s/token",
                        "--accept-server-license-terms", "--server-base-path", "/local", "--server-data-dir", "/s/server"])
        XCTAssertEqual(LocalEditor.cliPath(appPath: "/Applications/VS.app"), "/Applications/VS.app/Contents/Resources/app/bin/code-tunnel")
    }

    func testStopEndsTheServerWithItsChildren() async {
        let runner = FakeRunner()

        await LocalEditor.stopAll(folder: "/Users/me/Library/Application Support/CodeGrail/local-editor", runner: runner)

        XCTAssertEqual(runner.calls, [["pkill", "-f", #"\/Users\/me\/Library\/Application Support\/CodeGrail\/local-editor"#]])
    }

    func testAFolderWithoutContainerOpensAShellOnTheMac() {
        XCTAssertEqual(TerminalProfile.container.on(.mac, macShells: ["/bin/fish", "/bin/zsh"]), .mac(shell: "/bin/fish"))
        XCTAssertEqual(TerminalProfile.container.on(.mac, macShells: []), .mac(shell: "/bin/zsh"))
        XCTAssertEqual(TerminalProfile.all(macShells: ["/bin/zsh"], runtime: .mac), [.mac(shell: "/bin/zsh")])
        XCTAssertEqual(TerminalProfile.mac(shell: "/bin/zsh").on(.mac, macShells: ["/bin/fish"]), .mac(shell: "/bin/zsh"))
    }

    func testAFolderInAVMOpensTheShellOfTheVM() {
        XCTAssertEqual(TerminalProfile.container.on(.vm, macShells: ["/bin/zsh"]), .vm)
        XCTAssertEqual(TerminalProfile.all(macShells: ["/bin/zsh"], runtime: .vm), [.vm, .mac(shell: "/bin/zsh")])
        XCTAssertEqual(TerminalProfile(id: TerminalProfile.vm.id), .vm)
        XCTAssertTrue(TerminalProfile.vm.isSandbox)
        XCTAssertFalse(TerminalProfile.vm.isContainer)
    }
}
