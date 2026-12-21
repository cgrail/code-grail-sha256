import Network
import XCTest
@testable import WorkspaceCore

final class HostFilterProxyTests: XCTestCase {
    func testReadsTunnelsAndPlainRequests() throws {
        let tunnel = try XCTUnwrap(ProxyRequest(head: "CONNECT github.com:443 HTTP/1.1\r\nHost: github.com:443"))
        XCTAssertEqual(tunnel.host, "github.com")
        XCTAssertEqual(tunnel.port, 443)
        XCTAssertTrue(tunnel.isTunnel)
        XCTAssertEqual(ProxyRequest(head: "CONNECT [::1]:8443 HTTP/1.1")?.host, "::1")

        let plain = try XCTUnwrap(ProxyRequest(head: "GET http://example.com:8080/a/b?x=1 HTTP/1.1\r\nHost: example.com\r\nProxy-Connection: keep-alive\r\nConnection: keep-alive"))
        XCTAssertEqual(plain.host, "example.com")
        XCTAssertEqual(plain.port, 8080)
        XCTAssertFalse(plain.isTunnel)
        XCTAssertEqual(plain.forwardedHead, "GET /a/b?x=1 HTTP/1.1\r\nHost: example.com\r\nConnection: close\r\n\r\n")

        XCTAssertNil(ProxyRequest(head: "GET /local HTTP/1.1"), "only full addresses")
        XCTAssertNil(ProxyRequest(head: "CONNECT github.com HTTP/1.1"), "a tunnel needs a port")
        XCTAssertNil(ProxyRequest(head: "garbage"))
    }

    func testForwardsOnlyTheAllowedHosts() async throws {
        let server = try OneAnswerServer()
        var requests: [String] = []
        let lock = NSLock()
        let proxy = try HostFilterProxy(address: "127.0.0.1", allowedHosts: ["127.0.0.1"]) { host, allowed in
            lock.withLock { requests.append("\(host) \(allowed)") }
        }
        defer { proxy.stop() }
        XCTAssertTrue(proxy.allows("127.0.0.1"))
        XCTAssertFalse(proxy.allows("evil.example"))

        let configuration = URLSessionConfiguration.ephemeral
        configuration.connectionProxyDictionary = [kCFNetworkProxiesHTTPEnable: true, kCFNetworkProxiesHTTPProxy: "127.0.0.1",
                                                   kCFNetworkProxiesHTTPPort: Int(proxy.port)]
        let session = URLSession(configuration: configuration)
        let (body, _) = try await session.data(from: URL(string: "http://127.0.0.1:\(server.port)/page")!)
        XCTAssertEqual(String(decoding: body, as: UTF8.self), "GET /page HTTP/1.1")

        let (_, blocked) = try await session.data(from: URL(string: "http://localhost:\(server.port)/page")!)
        XCTAssertEqual((blocked as? HTTPURLResponse)?.statusCode, 403)
        XCTAssertEqual(lock.withLock { requests }, ["127.0.0.1 true", "localhost false"])
    }

    func testTunnelsToAnAllowedHostAndRefusesBadRequests() async throws {
        let server = try OneAnswerServer()
        let proxy = try HostFilterProxy(address: "127.0.0.1", allowedHosts: ["127.0.0.1"])
        defer { proxy.stop() }

        let tunnel = try await RawClient(port: proxy.port)
        let established = try await tunnel.send("CONNECT 127.0.0.1:\(server.port) HTTP/1.1\r\n\r\n")
        XCTAssertEqual(established, ProxyRequest.established)
        let answer = try await tunnel.send("GET /tunneled HTTP/1.1\r\n\r\n")
        XCTAssertTrue(answer.hasSuffix("GET /tunneled HTTP/1.1"), answer)

        let bad = try await RawClient(port: proxy.port).send("garbage\r\n\r\n")
        XCTAssertEqual(bad, ProxyRequest.badRequest)
        let blocked = try await RawClient(port: proxy.port).send("CONNECT evil.example:443 HTTP/1.1\r\n\r\n")
        XCTAssertTrue(blocked.hasPrefix("HTTP/1.1 403"))
    }

    func testAWildcardAllowsTheSubdomains() throws {
        let proxy = try HostFilterProxy(address: "127.0.0.1", allowedHosts: ["*.githubusercontent.com", "github.com"])
        defer { proxy.stop() }
        XCTAssertTrue(proxy.allows("objects.githubusercontent.com"))
        XCTAssertTrue(proxy.allows("A.B.GitHubUserContent.com"))
        XCTAssertTrue(proxy.allows("github.com"))
        XCTAssertFalse(proxy.allows("githubusercontent.com"), "the wildcard is for subdomains only")
        XCTAssertFalse(proxy.allows("api.github.com"), "a host without a wildcard has no subdomains")
        XCTAssertFalse(proxy.allows("evilgithubusercontent.com"))
    }

    func testAProxyWithoutAListAllowsAllHosts() throws {
        let proxy = try HostFilterProxy(address: "127.0.0.1", allowedHosts: nil)
        defer { proxy.stop() }
        XCTAssertTrue(proxy.allows("any.example"))
        XCTAssertGreaterThan(proxy.port, 0)
    }
}

/// A server that answers each request with its first line as the body.
private final class OneAnswerServer {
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
                let line = String(decoding: data ?? Data(), as: UTF8.self).components(separatedBy: "\r\n").first ?? ""
                let answer = "HTTP/1.1 200 OK\r\nContent-Length: \(line.utf8.count)\r\nConnection: close\r\n\r\n" + line
                connection.send(content: Data(answer.utf8), contentContext: .finalMessage, isComplete: true,
                                completion: .contentProcessed { _ in connection.cancel() })
            }
        }
        listener.start(queue: .global())
        ready.wait()
        port = listener.port?.rawValue ?? 0
    }

    deinit { listener.cancel() }
}

/// A TCP client that sends a text and returns the first answer.
private final class RawClient: @unchecked Sendable {
    private let connection: NWConnection

    init(port: UInt16) async throws {
        connection = NWConnection(host: "127.0.0.1", port: NWEndpoint.Port(rawValue: port)!, using: .tcp)
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            connection.stateUpdateHandler = { [connection] state in
                switch state {
                case .ready:
                    connection.stateUpdateHandler = nil
                    continuation.resume()
                case .failed(let error):
                    connection.stateUpdateHandler = nil
                    continuation.resume(throwing: error)
                default: break
                }
            }
            connection.start(queue: .global())
        }
    }

    deinit { connection.cancel() }

    func send(_ text: String) async throws -> String {
        connection.send(content: Data(text.utf8), completion: .contentProcessed { _ in })
        return try await withCheckedThrowingContinuation { continuation in
            connection.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { data, _, _, error in
                if let error { return continuation.resume(throwing: error) }
                continuation.resume(returning: String(decoding: data ?? Data(), as: UTF8.self))
            }
        }
    }
}
