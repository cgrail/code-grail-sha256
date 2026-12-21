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
        XCTAssertEqual(ContainerEnvironment.Network.allCases.map(\.title), ["Limited", "Full"])
    }

    func testReadsTheHostsOfATextField() {
        XCTAssertEqual(ContainerEnvironment.hosts(in: " pypi.org,, crates.io ,"), ["pypi.org", "crates.io"])
        XCTAssertEqual(ContainerEnvironment.hosts(in: "pypi.org\n\n  crates.io\n"), ["pypi.org", "crates.io"], "one host per line")
    }

    func testPackageManagersAddTheirRegistries() throws {
        var settings = AppSettings.defaults
        var access = settings.networkAccess(projectPath: "/p", name: "p")
        XCTAssertEqual(access.name, "p")
        XCTAssertFalse(access.packageManagers)
        access.hosts = ["example.com"]
        access.packageManagers = true
        settings.setNetworkAccess(access, projectPath: "/p")

        let hosts = settings.containerSettings(projectPath: "/p").extraAllowedHosts
        XCTAssertEqual(hosts.filter { $0 == "registry.npmjs.org" }.count, 1, "no host twice")
        XCTAssertTrue(hosts.contains("example.com"))
        XCTAssertTrue(hosts.contains("pypi.org"))

        let old = Data(#"{"id":"\#(UUID().uuidString)","name":"Old","network":"allowedHosts","hosts":[]}"#.utf8)
        XCTAssertFalse(try JSONDecoder().decode(ContainerEnvironment.self, from: old).packageManagers, "old settings load")
    }

    func testTheDialogChangesOnlyItsProject() {
        var settings = AppSettings.defaults
        let shared = ContainerEnvironment(name: "Python", hosts: ["pypi.org"])
        settings.environments = [shared]
        settings.setEnvironment(shared.id, projectPath: "/a")
        settings.setEnvironment(shared.id, projectPath: "/b")

        var access = settings.networkAccess(projectPath: "/a", name: "a")
        XCTAssertEqual(access, shared)
        access.network = .full
        settings.setNetworkAccess(access, projectPath: "/a")
        XCTAssertEqual(settings.environment(projectPath: "/a")?.network, .full)
        XCTAssertEqual(settings.environment(projectPath: "/b"), shared, "the other project keeps the old environment")

        var own = settings.networkAccess(projectPath: "/a", name: "a")
        own.hosts = ["crates.io"]
        settings.setNetworkAccess(own, projectPath: "/a")
        XCTAssertEqual(settings.environments.count, 2, "its own environment changes in place")
    }
}
