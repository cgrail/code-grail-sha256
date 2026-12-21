import XCTest
@testable import WorkspaceCore

final class ContainerPortsTests: XCTestCase {
    func testReadsThePortsAndTheRequestsOfTheRelay() async {
        let runner = FakeRunner()
        runner.on(["container", "exec", "ww-a", "sh", "-c", ContainerPortReport.script],
                  output: "5173\n3000\n80\nx\n3000\n---\nhttp://localhost:3000/\na\nb\nc\n")
        let report = await ContainerManager(runner: runner).portReport(name: "ww-a")
        XCTAssertEqual(report, ContainerPortReport(ports: [3000, 5173], openRequests: ["http://localhost:3000/", "a", "b"]))
        XCTAssertEqual(ContainerPortReport.parse("---\n"), ContainerPortReport(ports: [], openRequests: []))
        runner.on(["container", "exec", "ww-b"], status: 1)
        let missing = await ContainerManager(runner: runner).portReport(name: "ww-b")
        XCTAssertNil(missing)
    }

    func testOpensOnlyTheServersOfTheContainerWithTheirPortOnTheMac() {
        let forwards = [PortForward(containerPort: 3000, hostPort: 4000), PortForward(containerPort: 80, hostPort: 8080)]
        func action(_ request: String) -> ContainerPortReport.OpenAction { ContainerPortReport.action(for: request, forwards: forwards) }
        XCTAssertEqual(action("http://localhost:3000/app?x=1"), .open(URL(string: "http://localhost:4000/app?x=1")!))
        XCTAssertEqual(action("http://127.0.0.1/"), .open(URL(string: "http://localhost:8080/")!))
        XCTAssertEqual(action("http://[::1]:5173/"), .wait(port: 5173))
        XCTAssertEqual(action("https://example.com/"), .ignore)
        XCTAssertEqual(action("file:///etc/passwd"), .ignore)
        XCTAssertEqual(action("x-github-client://openRepo/https://github.com/a/b"), .ignore)
    }

    func testATerminalLinkToAServerOfTheContainerOpensWithItsPortOnTheMac() {
        let forwards = [PortForward(containerPort: 3000, hostPort: 4000)]
        func link(_ text: String, _ forwards: [PortForward]?) -> ContainerPortReport.OpenAction {
            ContainerPortReport.terminalLink(text, forwards: forwards)
        }
        XCTAssertEqual(link("http://localhost:3000/", forwards), .open(URL(string: "http://localhost:4000/")!))
        XCTAssertEqual(link("http://localhost:5173/", forwards), .wait(port: 5173))
        XCTAssertEqual(link("https://github.com/npm/cli", forwards), .open(URL(string: "https://github.com/npm/cli")!))
        XCTAssertEqual(link("http://localhost:3000/", nil), .open(URL(string: "http://localhost:3000/")!), "a shell on the Mac")
        XCTAssertEqual(link("file:///etc/passwd", nil), .ignore)
    }

    func testALinkOfVSCodeToAServerOfTheContainerOpensWithItsPortOnTheMac() {
        let editor = URL(string: "http://localhost:4711/container/abc/")!
        let forwards = [PortForward(containerPort: 3000, hostPort: 4711 + 1)]
        func link(_ text: String, _ forwards: [PortForward]?) -> ContainerPortReport.OpenAction {
            ContainerPortReport.editorLink(URL(string: text)!, editor: editor, forwards: forwards)
        }
        XCTAssertEqual(link("http://localhost:3000/login", forwards), .open(URL(string: "http://localhost:4712/login")!))
        XCTAssertEqual(link("http://127.0.0.1:5173/", forwards), .wait(port: 5173))
        XCTAssertEqual(link("http://localhost:4711/other", forwards), .open(URL(string: "http://localhost:4711/other")!),
                       "a page of VS Code itself")
        XCTAssertEqual(link("mailto:a@b.c", forwards), .open(URL(string: "mailto:a@b.c")!))
        XCTAssertEqual(link("http://localhost:3000/", nil), .open(URL(string: "http://localhost:3000/")!), "VS Code on the Mac")
    }

    func testReadsTheAddressOfTheContainer() async {
        let runner = FakeRunner()
        runner.on(["container", "inspect", "ww-a"], output: #"[{"id":"ww-a","configuration":{"networks":[{"network":"default"}]},"status":{"state":"running","networks":[{"ipv4Address":"192.168.64.57/24","ipv4Gateway":"192.168.64.1"}]}}]"#)
        runner.on(["container", "inspect", "ww-b"], output: "[]")
        let manager = ContainerManager(runner: runner)
        let address = await manager.address(name: "ww-a")
        let none = await manager.address(name: "ww-b")
        XCTAssertEqual(address, "192.168.64.57")
        XCTAssertNil(none)
    }
}
