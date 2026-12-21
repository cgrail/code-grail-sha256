import Network
import XCTest
@testable import WorkspaceCore

final class EditorProxyTests: XCTestCase {
    func testRouteNameIsTheFirstPathSegment() {
        XCTAssertEqual(ProxyHead.routeName(of: "GET /ww-a/static/x.js HTTP/1.1\r\nHost: h"), "ww-a")
        XCTAssertEqual(ProxyHead.routeName(of: "GET /ww-a?tkn=1 HTTP/1.1"), "ww-a")
        XCTAssertNil(ProxyHead.routeName(of: "GET /?tkn=1 HTTP/1.1"))
        XCTAssertNil(ProxyHead.routeName(of: "garbage"))
    }

    func testRequestClosesTheConnectionUnlessItIsAWebSocket() {
        let plain = ProxyHead.forwarded("GET /a HTTP/1.1\r\nHost: h\r\nConnection: keep-alive\r\nKeep-Alive: 5")
        XCTAssertEqual(plain, "GET /a HTTP/1.1\r\nHost: h\r\nConnection: close\r\n\r\n")

        let socket = "GET /a HTTP/1.1\r\nConnection: Upgrade\r\nUpgrade: websocket"
        XCTAssertEqual(ProxyHead.forwarded(socket), socket + "\r\n\r\n")
    }

    func testSendsEachPathToItsEditorAndRefusesUnknownPaths() async throws {
        let editor = try EchoServer()
        let proxy = EditorProxy(port: 0)
        try proxy.start()
        try proxy.start()
        proxy.setRoute("ww-a", port: Int(editor.port))
        let base = "http://127.0.0.1:\(try XCTUnwrap(proxy.port))"

        let (body, _) = try await URLSession.shared.data(from: URL(string: base + "/ww-a/page?x=1")!)
        let echoed = String(decoding: body, as: UTF8.self)
        XCTAssertTrue(echoed.hasPrefix("GET /ww-a/page?x=1 HTTP/1.1"), echoed)
        XCTAssertTrue(echoed.contains("Connection: close"), echoed)

        // A VM has its own address.
        proxy.setRoute("cg-b", port: Int(editor.port), host: "localhost")
        let (vmBody, _) = try await URLSession.shared.data(from: URL(string: base + "/cg-b/page")!)
        XCTAssertTrue(String(decoding: vmBody, as: UTF8.self).hasPrefix("GET /cg-b/page HTTP/1.1"))

        proxy.setRoute("ww-a", port: nil)
        let (_, response) = try await URLSession.shared.data(from: URL(string: base + "/ww-a/page")!)
        XCTAssertEqual((response as? HTTPURLResponse)?.statusCode, 404)
    }

    func testStartFailsWhenThePortIsInUse() throws {
        let first = EditorProxy(port: 0)
        try first.start()
        XCTAssertThrowsError(try EditorProxy(port: try XCTUnwrap(first.port)).start())
    }
}

/// An editor stand-in: it answers each request with the request head that it got.
private final class EchoServer {
    private let listener: NWListener
    let port: UInt16

    init() throws {
        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = .hostPort(host: .ipv4(.loopback), port: .any)
        listener = try NWListener(using: parameters)
        let ready = DispatchSemaphore(value: 0)
        listener.stateUpdateHandler = { if case .ready = $0 { ready.signal() } }
        listener.newConnectionHandler = { connection in
            connection.start(queue: .global())
            connection.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { data, _, _, _ in
                let head = data ?? Data()
                let reply = Data("HTTP/1.1 200 OK\r\nContent-Length: \(head.count)\r\nConnection: close\r\n\r\n".utf8) + head
                connection.send(content: reply, contentContext: .finalMessage, isComplete: true,
                                completion: .contentProcessed { _ in connection.cancel() })
            }
        }
        listener.start(queue: .global())
        ready.wait()
        port = listener.port!.rawValue
    }

    deinit { listener.cancel() }
}
