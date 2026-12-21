import XCTest
@testable import WorkspaceCore

final class PortForwardingTests: XCTestCase {
    func testReadsForwardPortsFromDevContainerWithComments() {
        let file = """
            {
              // The web app
              "name": "app", /* "forwardPorts": [1] */
              "image": "http://example.com/x",
              "forwardPorts": [3000, "5173", "localhost:8080", "db:5432",],
            }
            """
        let mappings = [PortMapping(containerPort: 3000, hostPort: 4000), PortMapping(containerPort: 9000), PortMapping(containerPort: 0)]
        let pinned = PortForwarding.pinned(in: "/w", mappings: mappings) { path in
            path == "/w/.devcontainer/devcontainer.json" ? file : nil
        }
        XCTAssertEqual(pinned, [PortMapping(containerPort: 3000, hostPort: 4000), PortMapping(containerPort: 9000),
                                PortMapping(containerPort: 5173), PortMapping(containerPort: 8080)])
    }

    func testUsesTheFileInTheProjectFolderAndNoFile() {
        XCTAssertEqual(PortForwarding.pinned(in: "/w", mappings: []) { $0 == "/w/.devcontainer.json" ? #"{"forwardPorts":[4000]}"# : nil },
                       [PortMapping(containerPort: 4000)])
        XCTAssertEqual(PortForwarding.pinned(in: "/w", mappings: [PortMapping(containerPort: 1)]) { _ in "not json" },
                       [PortMapping(containerPort: 1)])
    }

    func testMappingsReadAPortOrAPortAndItsPortOnTheMac() {
        let mappings = PortMapping.parse(" 3000:4000, 5173 ,x, 1:2:3, 0, 8080:70000")
        XCTAssertEqual(mappings, [PortMapping(containerPort: 3000, hostPort: 4000), PortMapping(containerPort: 5173)])
    }

    func testPlanForwardsFoundAndPinnedPortsAndKeepsTheirPortsOnTheMac() {
        var next = 50000
        let freePort = { () -> Int? in
            next += 1
            return next
        }
        let plan = PortForwarding.plan(pinned: [PortMapping(containerPort: 3000, hostPort: 4000)], found: [5173, 5432, 3000],
                                       current: [], isFree: { $0 != 5432 }, freePort: freePort)
        XCTAssertEqual(plan, [PortForward(containerPort: 3000, hostPort: 4000), PortForward(containerPort: 5173, hostPort: 5173),
                              PortForward(containerPort: 5432, hostPort: 50001)])
        // The app listens on the current ports, so they are not free, and they stay. A stopped server loses its port.
        let again = PortForwarding.plan(pinned: [PortMapping(containerPort: 3000)], found: [5432],
                                        current: plan, isFree: { _ in false }, freePort: freePort)
        XCTAssertEqual(again, [PortForward(containerPort: 3000, hostPort: 4000), PortForward(containerPort: 5432, hostPort: 50001)],
                       "a mapping without its own port keeps the port on the Mac")
        XCTAssertEqual(PortForwarding.plan(pinned: [], found: [1], current: [], isFree: { _ in false }, freePort: { nil }), [])
    }

    func testTheTableShowsTheForwardsThenTheMappingsThatDoNotListenYet() {
        let mappings = [PortMapping(containerPort: 9000, hostPort: 4000), PortMapping(containerPort: 3000)]
        let rows = PortRow.rows(forwards: [PortForward(containerPort: 3000, hostPort: 3000), PortForward(containerPort: 5173, hostPort: 5173)],
                                mappings: mappings, servers: [5173])
        XCTAssertEqual(rows, [PortRow(containerPort: 3000, hostPort: 3000, mapping: mappings[1], hasServer: false),
                              PortRow(containerPort: 5173, hostPort: 5173, mapping: nil, hasServer: true),
                              PortRow(containerPort: 9000, hostPort: nil, mapping: mappings[0], hasServer: false)])
        XCTAssertEqual(PortMapping.from(container: "3000", mac: " "), PortMapping(containerPort: 3000))
        XCTAssertEqual(PortMapping.from(container: "3000", mac: "4000"), PortMapping(containerPort: 3000, hostPort: 4000))
        XCTAssertNil(PortMapping.from(container: "3000:4000", mac: ""))
        XCTAssertNil(PortMapping.from(container: "x", mac: ""))
        XCTAssertNil(PortMapping.from(container: "3000", mac: "x"))
    }

    func testAPortGoesBackToItsOwnPortOnTheMacWhenItIsFreeAgain() {
        let plan = PortForwarding.plan(pinned: [], found: [3000], current: [PortForward(containerPort: 3000, hostPort: 51807)],
                                       isFree: { $0 == 3000 }, freePort: { nil })
        XCTAssertEqual(plan, [PortForward(containerPort: 3000, hostPort: 3000)])
    }
}
