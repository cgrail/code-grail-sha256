import Foundation
import Network

/// An HTTP proxy on the Mac for a VM on the host-only network: it connects only to the allowed hosts.
/// The VM can reach no other host, so the agent in the VM cannot go around it, also with sudo.
public final class HostFilterProxy: @unchecked Sendable {
    private let queue = DispatchQueue(label: "CodeGrail.HostFilterProxy")
    private let listener: NWListener
    /// The hosts that the VM can reach, or `nil` for all hosts. `*.example.com` allows all subdomains of `example.com`.
    private let allowedHosts: Set<String>?
    /// Gets each request: the host and if the proxy allowed it.
    private let onRequest: @Sendable (_ host: String, _ allowed: Bool) -> Void

    /// The port that the proxy listens on.
    public private(set) var port: UInt16 = 0

    /// Listens on `address`, for example the address of the Mac on the host-only network, on a free port.
    public init(address: String, allowedHosts: [String]?,
                onRequest: @escaping @Sendable (String, Bool) -> Void = { _, _ in }) throws {
        self.allowedHosts = allowedHosts.map { Set($0.map { $0.lowercased() }) }
        self.onRequest = onRequest
        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = .hostPort(host: NWEndpoint.Host(address), port: .any)
        listener = try NWListener(using: parameters)
        let done = DispatchSemaphore(value: 0)
        var failure: Error?
        listener.stateUpdateHandler = { state in
            switch state {
            case .ready: done.signal()
            case .failed(let error), .waiting(let error):
                failure = error
                done.signal()
            default: break
            }
        }
        listener.newConnectionHandler = { [weak self] in self?.accept($0) }
        listener.start(queue: queue)
        done.wait()
        listener.stateUpdateHandler = nil
        if let failure {
            listener.cancel()
            throw failure
        }
        port = listener.port?.rawValue ?? 0
    }

    public func stop() {
        listener.cancel()
    }

    public func allows(_ host: String) -> Bool {
        guard let allowedHosts else { return true }
        let host = host.lowercased()
        if allowedHosts.contains(host) { return true }
        // Each parent domain of the host, as a wildcard: a.b.example.com gives *.b.example.com, *.example.com and *.com.
        var parts = host.split(separator: ".").dropFirst()
        while !parts.isEmpty {
            if allowedHosts.contains("*." + parts.joined(separator: ".")) { return true }
            parts = parts.dropFirst()
        }
        return false
    }

    private func accept(_ client: NWConnection) {
        client.start(queue: queue)
        readHead(of: client, buffer: Data())
    }

    private func readHead(of client: NWConnection, buffer: Data) {
        client.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { [weak self] data, _, isComplete, error in
            var buffer = buffer
            if let data { buffer.append(data) }
            guard let self, let end = buffer.range(of: Data("\r\n\r\n".utf8)) else {
                if self == nil || isComplete || error != nil || buffer.count > 65_536 {
                    client.cancel()
                } else {
                    self?.readHead(of: client, buffer: buffer)
                }
                return
            }
            let head = String(decoding: buffer[..<end.lowerBound], as: UTF8.self)
            let rest = Data(buffer[end.upperBound...])
            guard let request = ProxyRequest(head: head) else {
                return self.reply(ProxyRequest.badRequest, to: client)
            }
            let allowed = self.allows(request.host)
            self.onRequest(request.host, allowed)
            guard allowed, let port = NWEndpoint.Port(rawValue: request.port) else {
                return self.reply(ProxyRequest.forbidden, to: client)
            }
            let backend = NWConnection(host: NWEndpoint.Host(request.host), port: port, using: .tcp)
            if request.isTunnel {
                client.send(content: Data(ProxyRequest.established.utf8), completion: .contentProcessed { _ in })
                Bridge(client: client, backend: backend).start(sending: rest, queue: self.queue)
            } else {
                Bridge(client: client, backend: backend).start(sending: Data(request.forwardedHead.utf8) + rest, queue: self.queue)
            }
        }
    }

    private func reply(_ text: String, to client: NWConnection) {
        client.send(content: Data(text.utf8), contentContext: .finalMessage, isComplete: true,
                    completion: .contentProcessed { _ in client.cancel() })
    }
}

/// The head of a request to the proxy: `CONNECT host:443` for HTTPS, or `GET http://host/path` for HTTP.
struct ProxyRequest: Equatable {
    static let established = "HTTP/1.1 200 Connection Established\r\n\r\n"
    static let forbidden: String = {
        let body = "The firewall of Code Grail blocks this host.\n"
        return "HTTP/1.1 403 Forbidden\r\nContent-Type: text/plain\r\nContent-Length: \(body.utf8.count)\r\nConnection: close\r\n\r\n" + body
    }()
    static let badRequest = "HTTP/1.1 400 Bad Request\r\nContent-Length: 0\r\nConnection: close\r\n\r\n"

    let host: String
    let port: UInt16
    let isTunnel: Bool
    /// For HTTP: the head for the server, with the path in place of the full address and `Connection: close`.
    let forwardedHead: String

    init?(head: String) {
        var lines = head.components(separatedBy: "\r\n")
        let parts = lines.first?.split(separator: " ").map(String.init) ?? []
        guard parts.count == 3 else { return nil }
        if parts[0].uppercased() == "CONNECT" {
            // `host:port`, or `[v6]:port`.
            guard let colon = parts[1].lastIndex(of: ":"), let port = UInt16(parts[1][colon...].dropFirst()) else { return nil }
            host = parts[1][..<colon].trimmingCharacters(in: CharacterSet(charactersIn: "[]"))
            self.port = port
            isTunnel = true
            forwardedHead = ""
        } else {
            guard let url = URLComponents(string: parts[1]), url.scheme?.lowercased() == "http", let host = url.host, !host.isEmpty else { return nil }
            self.host = host
            port = UInt16(url.port ?? 80)
            isTunnel = false
            let path = (url.percentEncodedPath.isEmpty ? "/" : url.percentEncodedPath) + (url.percentEncodedQuery.map { "?" + $0 } ?? "")
            lines[0] = [parts[0], path, parts[2]].joined(separator: " ")
            lines.removeAll { line in
                let lower = line.lowercased()
                return lower.hasPrefix("proxy-") || lower.hasPrefix("connection:") || lower.hasPrefix("keep-alive:")
            }
            forwardedHead = (lines + ["Connection: close", "", ""]).joined(separator: "\r\n")
        }
        guard !host.isEmpty else { return nil }
    }
}
