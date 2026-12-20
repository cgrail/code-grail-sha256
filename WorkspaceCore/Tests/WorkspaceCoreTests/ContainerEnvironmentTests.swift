import XCTest
@testable import WorkspaceCore

final class ContainerEnvironmentTests: XCTestCase {
    func testTheEnvironmentOfAProjectSetsTheHostsAndTheFirewallOfItsContainers() {
        var settings = AppSettings.defaults
        let python = ContainerEnvironment(name: "Python", hosts: ["pypi.org", "registry.npmjs.org"])
        let open = ContainerEnvironment(name: "Open", network: .full)
        settings.environments = [python, open]

        XCTAssertEqual(settings.containerSettings(projectPath: "/p"), settings, "Default keeps the settings")
        settings.setEnvironment(python.id, projectPath: "/p")
        XCTAssertEqual(settings.environment(projectPath: "/p"), python)
        XCTAssertEqual(settings.containerSettings(projectPath: "/p").extraAllowedHosts, ["registry.npmjs.org", "pypi.org"])
        XCTAssertTrue(settings.containerSettings(projectPath: "/p").firewallEnabled)
        XCTAssertEqual(settings.containerSettings(projectPath: "/other"), settings)

        settings.setEnvironment(open.id, projectPath: "/p")
        XCTAssertFalse(settings.containerSettings(projectPath: "/p").firewallEnabled)

        settings.firewallEnabled = false
        settings.setEnvironment(python.id, projectPath: "/p")
        XCTAssertFalse(settings.containerSettings(projectPath: "/p").firewallEnabled, "the settings can turn the firewall off")

        settings.environments = [open]
        XCTAssertNil(settings.environment(projectPath: "/p"), "a removed environment gives Default")
        XCTAssertEqual(ContainerEnvironment.Network.allCases.map(\.title), ["Allowed hosts", "Full"])
    }

    func testReadsTheHostsOfATextField() {
        XCTAssertEqual(ContainerEnvironment.hosts(in: " pypi.org,, crates.io ,"), ["pypi.org", "crates.io"])
    }
}
