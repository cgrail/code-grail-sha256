import XCTest
@testable import WorkspaceCore

final class MacFirewallTests: XCTestCase {
    private let app = "/Apps/Code Grail.app"

    private func blocks(state: String, app answer: String = "") async -> Bool {
        let runner = FakeRunner()
        runner.on([MacFirewall.tool, "--getglobalstate"], output: state)
        runner.on([MacFirewall.tool, "--getappblocked"], output: answer)
        return await MacFirewall.blocksIncoming(appPath: app, runner: runner)
    }

    func testBlocksWhenTheMacBlocksAllOrTheApp() async {
        let blocksAll = await blocks(state: "Firewall is blocking all non-essential incoming connections. (State = 2)\n")
        let blocksApp = await blocks(state: "Firewall is enabled. (State = 1)\n", app: "Incoming connection to \(app) is blocked.\n")
        let permitsApp = await blocks(state: "Firewall is enabled. (State = 1)\n", app: "Incoming connection to \(app) is permitted.\n")
        let off = await blocks(state: "Firewall is disabled. (State = 0)\n")
        let unknown = await blocks(state: "")
        XCTAssertEqual([blocksAll, blocksApp, permitsApp, off, unknown], [true, true, false, false, false])
    }

    func testAllowCommandUnblocksTheApp() throws {
        XCTAssertEqual(MacFirewall.allowCommand(appPath: app),
                       "sudo /usr/libexec/ApplicationFirewall/socketfilterfw --setblockall off --add '/Apps/Code Grail.app' --unblockapp '/Apps/Code Grail.app'")
        XCTAssertEqual(MacFirewall.settingsURL.scheme, "x-apple.systempreferences")
    }
}
