import Foundation
import Network

/// The listeners on the Mac for the forwarded ports of the containers. Each listens on `127.0.0.1:<hostPort>`
/// and sends its connections to the container port at the address of the container.
public final class PortForwarders: @unchecked Sendable {
    private let queue = DispatchQueue(label: "CodeGrail.PortForwarders")
    private let lock = NSLock()
    /// The listeners by owner, like the path of a folder, then by host port.
    private var listeners: [String: [Int: (forward: PortForward, address: String, listener: NWListener)]] = [:]

    public init() {}

    /// Forwards `forwards` of `owner` to `address` and stops its other listeners.
    /// Returns the forwards that listen: a port that another program took in the meantime stays out.
    @discardableResult
    public func set(_ forwards: [PortForward], address: String, owner: String) -> [PortForward] {
        lock.withLock {
            var current = listeners[owner] ?? [:]
            for (port, entry) in current where !forwards.contains(entry.forward) || entry.address != address {
                stop(entry.listener)
                current[port] = nil
            }
            for forward in forwards where current[forward.hostPort] == nil {
                if let listener = listen(forward, address: address) {
                    current[forward.hostPort] = (forward, address, listener)
                }
            }
            listeners[owner] = current.isEmpty ? nil : current
            return forwards.filter { current[$0.hostPort]?.forward == $0 }
        }
    }

    /// Stops the listeners of all owners that are not in `owners`.
    public func keep(owners: Set<String>) {
        lock.withLock {
            for (owner, entries) in listeners where !owners.contains(owner) {
                entries.values.forEach { stop($0.listener) }
                listeners[owner] = nil
            }
        }
    }

    /// Stops `listener` and waits until its port is free.
    private func stop(_ listener: NWListener) {
        let done = DispatchSemaphore(value: 0)
        listener.stateUpdateHandler = { if case .cancelled = $0 { done.signal() } }
        listener.cancel()
        _ = done.wait(timeout: .now() + 1)
    }

    private func listen(_ forward: PortForward, address: String) -> NWListener? {
        guard let port = UInt16(exactly: forward.hostPort).flatMap(NWEndpoint.Port.init(rawValue:)),
              let target = UInt16(exactly: forward.containerPort).flatMap(NWEndpoint.Port.init(rawValue:)) else { return nil }
        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = .hostPort(host: .ipv4(.loopback), port: port)
        // A port of a stopped listener is free again at once, for example after a change of a mapping.
        parameters.allowLocalEndpointReuse = true
        guard let listener = try? NWListener(using: parameters) else { return nil }
        let done = DispatchSemaphore(value: 0)
        var isReady = false
        listener.stateUpdateHandler = { state in
            switch state {
            case .ready:
                isReady = true
                done.signal()
            case .failed, .waiting, .cancelled: done.signal()
            default: break
            }
        }
        listener.newConnectionHandler = { [queue] client in
            client.start(queue: queue)
            Bridge(client: client, backend: NWConnection(host: NWEndpoint.Host(address), port: target, using: .tcp))
                .start(sending: Data(), queue: queue)
        }
        listener.start(queue: queue)
        done.wait()
        listener.stateUpdateHandler = nil
        guard isReady else {
            listener.cancel()
            return nil
        }
        return listener
    }
}
