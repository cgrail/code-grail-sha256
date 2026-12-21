import Foundation

/// A port of a server in the container that the Mac reaches on `127.0.0.1:<hostPort>`.
public struct PortForward: Equatable, Identifiable, Sendable {
    /// The port that the server in the container listens on, also when it listens only on localhost.
    public let containerPort: Int
    /// The port on the Mac. The same as `containerPort` when it is free, or the port of a `PortMapping`.
    public let hostPort: Int

    public init(containerPort: Int, hostPort: Int) {
        self.containerPort = containerPort
        self.hostPort = hostPort
    }

    public var id: Int { containerPort }
}

/// A port of a container that the user sets: the Mac forwards it also before a server listens on it,
/// on `hostPort` or on the same port.
public struct PortMapping: Codable, Hashable, Sendable {
    public let containerPort: Int
    public let hostPort: Int?

    public init(containerPort: Int, hostPort: Int? = nil) {
        self.containerPort = containerPort
        self.hostPort = hostPort
    }

    /// Reads `3000, 3000:4000`: a port, or a port in the container and its port on the Mac. Wrong entries stay out.
    public static func parse(_ text: String) -> [PortMapping] {
        text.split(separator: ",").compactMap { entry in
            let parts = entry.split(separator: ":").map { Int($0.trimmingCharacters(in: .whitespaces)) }
            guard let first = parts.first, let port = first, PortForwarding.isValid(port), parts.count <= 2 else { return nil }
            guard parts.count == 2 else { return PortMapping(containerPort: port) }
            guard let host = parts[1], PortForwarding.isValid(host) else { return nil }
            return PortMapping(containerPort: port, hostPort: host)
        }
    }

    /// The text that `parse` reads.
    public static func text(_ mappings: [PortMapping]) -> String {
        mappings.map { mapping in mapping.hostPort.map { "\(mapping.containerPort):\($0)" } ?? String(mapping.containerPort) }
            .joined(separator: ", ")
    }
}

/// Plans the forwarded ports of a container: the ports that the user sets, the `forwardPorts` of `devcontainer.json`,
/// and the servers that the relay in the container finds.
public enum PortForwarding {
    /// The ports of the user, then the `forwardPorts` of the dev container file in `folder`, each port once.
    public static func pinned(in folder: String, mappings: [PortMapping], read: (String) -> String?) -> [PortMapping] {
        let file = read(folder + "/.devcontainer/devcontainer.json") ?? read(folder + "/.devcontainer.json")
        var result: [PortMapping] = []
        for mapping in mappings + (file.map(forwardPorts(inJSONC:)) ?? []).map({ PortMapping(containerPort: $0) })
        where isValid(mapping.containerPort) && !result.contains(where: { $0.containerPort == mapping.containerPort }) {
            result.append(mapping)
        }
        return result
    }

    /// Gives each pinned and each found port a port on the Mac. A port that is forwarded already keeps its port on the Mac,
    /// unless its mapping asks for another one.
    /// - Parameters:
    ///   - isFree: tells if a port on the Mac is free. The ports of `current` are not free: the app listens on them.
    ///   - freePort: a free port on the Mac, for a port that another program uses.
    public static func plan(pinned: [PortMapping], found: [Int], current: [PortForward],
                            isFree: (Int) -> Bool, freePort: () -> Int?) -> [PortForward] {
        var wanted = pinned
        for port in found where isValid(port) && !wanted.contains(where: { $0.containerPort == port }) {
            wanted.append(PortMapping(containerPort: port))
        }
        var used: Set<Int> = []
        var kept: [Int: PortForward] = [:]
        for mapping in wanted {
            guard let forward = current.first(where: { $0.containerPort == mapping.containerPort }),
                  mapping.hostPort == nil || mapping.hostPort == forward.hostPort else { continue }
            kept[mapping.containerPort] = forward
            used.insert(forward.hostPort)
        }
        return wanted.compactMap { mapping in
            if let forward = kept[mapping.containerPort] { return forward }
            let port = mapping.hostPort ?? mapping.containerPort
            guard let hostPort = (isFree(port) && !used.contains(port)) ? port : freePort(), !used.contains(hostPort) else { return nil }
            used.insert(hostPort)
            return PortForward(containerPort: mapping.containerPort, hostPort: hostPort)
        }
    }

    /// `forwardPorts` of a `devcontainer.json`: numbers, or strings such as `"3000"` and `"localhost:3000"`.
    /// Ports of other hosts, such as `"db:5432"`, are for other containers and stay out.
    static func forwardPorts(inJSONC text: String) -> [Int] {
        guard let data = jsonWithoutComments(text).data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let entries = object["forwardPorts"] as? [Any] else { return [] }
        return entries.compactMap { entry in
            if let port = entry as? Int { return port }
            guard let text = entry as? String else { return nil }
            let parts = text.split(separator: ":")
            if parts.count == 1 { return Int(parts[0]) }
            return ["localhost", "127.0.0.1"].contains(String(parts[0])) ? Int(parts[1]) : nil
        }
    }

    /// Dev container files are JSON with comments and trailing commas. This removes both.
    static func jsonWithoutComments(_ text: String) -> String {
        var result = ""
        var index = text.startIndex
        var inString = false
        while index < text.endIndex {
            let char = text[index]
            let next = text.index(after: index)
            let following = next < text.endIndex ? text[next] : nil
            if inString {
                result.append(char)
                if char == "\\", next < text.endIndex {
                    result.append(text[next])
                    index = text.index(after: next)
                    continue
                }
                if char == "\"" { inString = false }
            } else if char == "/" && following == "/" {
                index = text[index...].firstIndex(of: "\n") ?? text.endIndex
                continue
            } else if char == "/" && following == "*" {
                index = text[next...].range(of: "*/")?.upperBound ?? text.endIndex
                continue
            } else {
                if char == "\"" { inString = true }
                result.append(char)
            }
            index = next
        }
        // shortcut: also changes ", }" inside strings; parse properly if a file needs that.
        return result.replacingOccurrences(of: #",\s*([}\]])"#, with: "$1", options: .regularExpression)
    }

    static func isValid(_ port: Int) -> Bool { (1...65535).contains(port) }
}
