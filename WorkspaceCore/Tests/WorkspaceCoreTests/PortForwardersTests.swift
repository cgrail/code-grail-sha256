import Network
import XCTest
@testable import WorkspaceCore

final class PortForwardersTests: XCTestCase {
    func testForwardsAConnectionToTheServerAndStopsWithItsOwner() throws {
        // A server that answers each connection with "hello".
        let server = try NWListener(using: .tcp, on: .any)
        let queue = DispatchQueue(label: "test")
        server.newConnectionHandler = { connection in
            connection.start(queue: queue)
            connection.send(content: Data("hello".utf8), isComplete: true, completion: .contentProcessed { _ in })
        }
        let ready = expectation(description: "server")
        server.stateUpdateHandler = { if case .ready = $0 { ready.fulfill() } }
        server.start(queue: queue)
        wait(for: [ready], timeout: 5)
        defer { server.cancel() }
        let serverPort = Int(server.port!.rawValue)

        let hostPort = freePort()
        let forwarders = PortForwarders()
        let forward = PortForward(containerPort: serverPort, hostPort: hostPort)
        XCTAssertEqual(forwarders.set([forward], address: "127.0.0.1", owner: "/a"), [forward])
        XCTAssertEqual(forwarders.set([forward], address: "127.0.0.1", owner: "/b"), [], "the port is in use")

        let answer = expectation(description: "answer")
        let client = NWConnection(host: "127.0.0.1", port: NWEndpoint.Port(rawValue: UInt16(hostPort))!, using: .tcp)
        client.start(queue: queue)
        client.receive(minimumIncompleteLength: 5, maximumLength: 5) { data, _, _, _ in
            XCTAssertEqual(data.map { String(decoding: $0, as: UTF8.self) }, "hello")
            answer.fulfill()
        }
        wait(for: [answer], timeout: 5)
        client.cancel()

        forwarders.keep(owners: [])
        XCTAssertEqual(forwarders.set([forward], address: "127.0.0.1", owner: "/b"), [forward], "the port is free again")
        forwarders.keep(owners: [])
    }

    /// A port that the system gives, then frees again.
    private func freePort() -> Int {
        let socketHandle = socket(AF_INET, SOCK_STREAM, 0)
        defer { close(socketHandle) }
        var address = sockaddr_in()
        address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        address.sin_family = sa_family_t(AF_INET)
        address.sin_addr.s_addr = inet_addr("127.0.0.1")
        var length = socklen_t(MemoryLayout<sockaddr_in>.size)
        withUnsafeMutablePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                _ = Darwin.bind(socketHandle, $0, length)
                _ = getsockname(socketHandle, $0, &length)
            }
        }
        return Int(UInt16(bigEndian: address.sin_port))
    }
}
