import Foundation
import Network

/// Gives all editors one address: `http://127.0.0.1:<port>/<container name>/`.
/// The browser keeps the VS Code settings, keybindings, turned-off extensions and layout for each
/// address. With one address, all editors share them, also after a restart.
public final class EditorProxy: @unchecked Sendable {
    public static let standardPort: UInt16 = 47800

    private let requestedPort: UInt16
    private let queue = DispatchQueue(label: "CodeGrail.EditorProxy")
    private let lock = NSLock()
    private var routes: [String: (host: NWEndpoint.Host, port: NWEndpoint.Port)] = [:]
    private var listener: NWListener?

    /// `port` 0 lets the system select a free port.
    public init(port: UInt16 = standardPort) {
        requestedPort = port
    }

    /// The port that the proxy listens on, or `nil` before `start()`.
    public var port: UInt16? {
        lock.withLock { listener?.port?.rawValue }
    }

    /// Listens on 127.0.0.1. Does nothing when the proxy listens already.
    /// Throws when the port is in use, for example by a second copy of the app.
    public func start() throws {
        try lock.withLock {
            guard listener == nil else { return }
            let parameters = NWParameters.tcp
            parameters.requiredLocalEndpoint = .hostPort(host: .ipv4(.loopback),
                                                         port: NWEndpoint.Port(rawValue: requestedPort) ?? .any)
            parameters.allowLocalEndpointReuse = true
            let newListener = try NWListener(using: parameters)
            let done = DispatchSemaphore(value: 0)
            var failure: Error?
            newListener.stateUpdateHandler = { state in
                switch state {
                case .ready: done.signal()
                case .failed(let error), .waiting(let error):
                    failure = error
                    done.signal()
                default: break
                }
            }
            newListener.newConnectionHandler = { [weak self] in self?.accept($0) }
            newListener.start(queue: queue)
            done.wait()
            newListener.stateUpdateHandler = nil
            if let failure {
                newListener.cancel()
                throw failure
            }
            listener = newListener
        }
    }

    /// Sends the requests for `/<name>/…` to the editor on `port` of `host`, for example the IP address of a VM.
    /// `nil` removes the route.
    public func setRoute(_ name: String, port: Int?, host: String = "127.0.0.1") {
        lock.withLock {
            routes[name] = port.flatMap { UInt16(exactly: $0) }.flatMap(NWEndpoint.Port.init(rawValue:))
                .map { (NWEndpoint.Host(host), $0) }
        }
    }

    private func accept(_ client: NWConnection) {
        client.start(queue: queue)
        readHead(of: client, buffer: Data())
    }

    /// Reads until the end of the request head, then connects the browser to the editor of the path.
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
            let route = ProxyHead.routeName(of: head).flatMap { name in self.lock.withLock { self.routes[name] } }
            guard let route else {
                client.send(content: Data(ProxyHead.notFound.utf8), contentContext: .finalMessage, isComplete: true,
                            completion: .contentProcessed { _ in client.cancel() })
                return
            }
            let backend = NWConnection(host: route.host, port: route.port, using: .tcp)
            let first = Data(ProxyHead.forwarded(head).utf8) + buffer[end.upperBound...]
            Bridge(client: client, backend: backend).start(sending: first, queue: self.queue)
        }
    }
}

/// Copies the bytes both ways between the browser and an editor, until both sides are done.
final class Bridge {
    private let client: NWConnection
    private let backend: NWConnection
    private var openDirections = 2

    init(client: NWConnection, backend: NWConnection) {
        self.client = client
        self.backend = backend
    }

    func start(sending first: Data, queue: DispatchQueue) {
        backend.stateUpdateHandler = { [self] state in
            // The editor does not answer, for example while it starts.
            switch state {
            case .waiting, .failed: cancel()
            default: break
            }
        }
        backend.start(queue: queue)
        if !first.isEmpty { backend.send(content: first, completion: .contentProcessed { _ in }) }
        pipe(from: client, to: backend)
        pipe(from: backend, to: client)
    }

    private func pipe(from source: NWConnection, to destination: NWConnection) {
        source.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { [self] data, _, isComplete, error in
            if let data, !data.isEmpty {
                destination.send(content: data, completion: .contentProcessed { _ in })
            }
            if error != nil { return cancel() }
            guard isComplete else { return pipe(from: source, to: destination) }
            destination.send(content: nil, contentContext: .finalMessage, isComplete: true,
                             completion: .contentProcessed { _ in })
            openDirections -= 1
            if openDirections == 0 { cancel() }
        }
    }

    private func cancel() {
        backend.stateUpdateHandler = nil
        client.cancel()
        backend.cancel()
    }
}

/// Reads and changes the head of an HTTP request for the proxy.
enum ProxyHead {
    static let notFound = "HTTP/1.1 404 Not Found\r\nContent-Length: 0\r\nConnection: close\r\n\r\n"

    /// The first segment of the path: `GET /ww-a/static/x HTTP/1.1` gives `ww-a`.
    static func routeName(of head: String) -> String? {
        let parts = head.prefix { !$0.isNewline }.split(separator: " ")
        guard parts.count == 3 else { return nil }
        let path = parts[1].prefix { $0 != "?" && $0 != "#" }
        return path.split(separator: "/").first.map(String.init)
    }

    /// The head with `Connection: close`, so that the browser opens a new connection for each request.
    /// A connection then never carries the requests of two editors.
    /// A WebSocket upgrade keeps its headers: it stays open, but only for one editor.
    static func forwarded(_ head: String) -> String {
        var lines = head.components(separatedBy: "\r\n")
        if lines.contains(where: { $0.lowercased().hasPrefix("upgrade:") }) { return head + "\r\n\r\n" }
        lines.removeAll { line in
            let lower = line.lowercased()
            return lower.hasPrefix("connection:") || lower.hasPrefix("keep-alive:")
        }
        return (lines + ["Connection: close", "", ""]).joined(separator: "\r\n")
    }
}
