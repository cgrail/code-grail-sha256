import Foundation

/// The outgoing connections of a container to one address and port.
public struct NetworkConnection: Equatable, Identifiable, Sendable {
    /// The host name from the allowed hosts, or `nil` for an address that the firewall does not know.
    public let host: String?
    public let address: String
    public let port: Int
    public let isAllowed: Bool
    /// How many connections the container opened.
    public let count: Int
    /// The time of the last connection, or `nil` when the log line has no time.
    public var lastSeen: Date? = nil

    public var id: String { "\(address):\(port):\(isAllowed)" }
}

/// Reads the network log that the firewall of the container writes to the container output.
/// The container can write the same lines, so the log is for a look only, not for security.
public enum NetworkLog {
    public static let marker = "ww-net "

    /// The connections in `output`, the most recent first.
    public static func connections(in output: String) -> [NetworkConnection] {
        var names: [String: String] = [:]
        var counts: [String: Int] = [:]
        var times: [String: Date] = [:]
        var order: [(address: String, port: Int, isAllowed: Bool)] = []
        for line in output.split(separator: "\n") {
            guard let range = line.range(of: marker) else { continue }
            let words = line[range.upperBound...].split(separator: " ")
            guard let kind = words.first else { continue }
            if kind == "host", words.count >= 3 {
                names[String(words[1])] = String(words[2])
                continue
            }
            guard kind == "allow" || kind == "block" else { continue }
            // For example `DST=93.184.215.14` and `DPT=443`.
            let fields = Dictionary(words.compactMap { word -> (String, String)? in
                let parts = word.split(separator: "=", maxSplits: 1)
                return parts.count == 2 ? (String(parts[0]), String(parts[1])) : nil
            }, uniquingKeysWith: { first, _ in first })
            guard let address = fields["DST"], let port = fields["DPT"].flatMap(Int.init) else { continue }
            let key = (address: address, port: port, isAllowed: kind == "allow")
            let id = "\(address):\(port):\(key.isAllowed)"
            counts[id, default: 0] += 1
            times[id] = time(line[..<range.lowerBound])
            order.removeAll { "\($0.address):\($0.port):\($0.isAllowed)" == id }
            order.append(key)
        }
        return order.reversed().map { key in
            let id = "\(key.address):\(key.port):\(key.isAllowed)"
            return NetworkConnection(host: names[key.address], address: key.address, port: key.port,
                                     isAllowed: key.isAllowed, count: counts[id] ?? 0, lastSeen: times[id])
        }
    }

    /// The time that `dmesg --time-format iso` writes before a line, for example `2026-12-19T10:22:33,123456+00:00`.
    static func time(_ prefix: Substring) -> Date? {
        let text = prefix.trimmingCharacters(in: .whitespaces).replacing(#/,\d+/#, with: "")
        return ISO8601DateFormatter().date(from: text)
    }
}

/// What **Allow** or **Block** in the network log does to the hosts of **Network Access** of the project.
public enum FirewallChange: Equatable, Sendable {
    case allow(String)
    case block(String)

    /// Allow for a blocked connection. Block only for a host of the list in `extraAllowedHosts`: the built-in hosts stay allowed.
    /// An address without a host name uses the address.
    public static func change(for connection: NetworkConnection, extraAllowedHosts: [String]) -> FirewallChange? {
        let name = connection.host ?? connection.address
        if !connection.isAllowed { return .allow(name) }
        return extraAllowedHosts.contains(name) ? .block(name) : nil
    }

    public func applied(to hosts: [String]) -> [String] {
        switch self {
        case .allow(let name): return hosts.contains(name) ? hosts : hosts + [name]
        case .block(let name): return hosts.filter { $0 != name }
        }
    }
}
