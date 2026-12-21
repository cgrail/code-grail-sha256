import Foundation

/// What the relay in a container reports: the ports of its servers, and the web addresses that programs in it
/// want to open with `xdg-open`. A program in the container writes both files, so the app trusts neither.
public struct ContainerPortReport: Equatable, Sendable {
    public let ports: [Int]
    public let openRequests: [String]

    static let portsFile = "/tmp/code-grail-ports"
    static let openFile = "/tmp/code-grail-open"
    static let separator = "---"
    /// The most addresses that the app opens per report, so that a program cannot fill the browser with tabs.
    static let maxOpenRequests = 3

    /// Shows the ports, then the requests, and empties the requests.
    static let script = "cat \(portsFile) 2>/dev/null; echo \(separator); "
        + "if [ -f \(openFile) ]; then mv \(openFile) \(openFile).read && cat \(openFile).read && rm -f \(openFile).read; fi"

    /// Reads the output of `script`. The Mac listens only on ports from 1024 up.
    static func parse(_ output: String) -> ContainerPortReport {
        let lines = output.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }
        let split = lines.firstIndex(of: separator) ?? lines.endIndex
        let ports = lines[..<split].compactMap { Int($0) }.filter { (1024...65535).contains($0) }
        let requests = lines[split...].dropFirst().filter { !$0.isEmpty }
        return ContainerPortReport(ports: Array(Set(ports)).sorted(), openRequests: Array(requests.prefix(maxOpenRequests)))
    }

    /// What the app does with a request of `xdg-open`.
    public enum OpenAction: Equatable, Sendable {
        /// Opens the address on the Mac: the address of a server in the container, with its port on the Mac.
        case open(URL)
        /// No server of the container is forwarded on this port yet. The app tries again with the next report.
        case wait(port: Int)
        /// Not the address of a server in the container, for example a page on the internet or a file.
        case ignore
    }

    /// What a click on a link in a terminal opens: a web page. `forwards` are the ports of the container
    /// of the terminal, or `nil` for a shell on the Mac. A link to a server of the container gets its port on the Mac.
    public static func terminalLink(_ link: String, forwards: [PortForward]?) -> OpenAction {
        if let forwards, case let action = action(for: link, forwards: forwards), action != .ignore { return action }
        guard let url = URL(string: link), ["http", "https"].contains(url.scheme?.lowercased()) else { return .ignore }
        return .open(url)
    }

    /// What a link of VS Code opens, like a page that a program in its terminal opens. `editor` is the address of VS Code,
    /// `forwards` the ports of its container, or `nil` without a container. The pages of VS Code itself
    /// and links that are not web pages open as they are.
    public static func editorLink(_ url: URL, editor: URL, forwards: [PortForward]?) -> OpenAction {
        let isEditor = url.host == editor.host && url.port == editor.port
        guard !isEditor, forwards != nil, ["http", "https"].contains(url.scheme?.lowercased()) else { return .open(url) }
        return terminalLink(url.absoluteString, forwards: forwards)
    }

    public static func action(for request: String, forwards: [PortForward]) -> OpenAction {
        guard var components = URLComponents(string: request), ["http", "https"].contains(components.scheme?.lowercased()),
              let host = components.host?.lowercased(), ["localhost", "127.0.0.1", "0.0.0.0", "::1", "[::1]"].contains(host)
        else { return .ignore }
        let port = components.port ?? (components.scheme?.lowercased() == "https" ? 443 : 80)
        guard let forward = forwards.first(where: { $0.containerPort == port }) else { return .wait(port: port) }
        components.host = "localhost"
        components.port = forward.hostPort
        return components.url.map(OpenAction.open) ?? .ignore
    }
}

extension ContainerManager {
    /// The report of the relay in the running container `name`, or `nil` when the container does not answer.
    public func portReport(name: String) async -> ContainerPortReport? {
        guard let result = try? await runner.run(Self.tool, ["exec", name, "sh", "-c", ContainerPortReport.script]),
              result.succeeded else { return nil }
        return ContainerPortReport.parse(result.output)
    }

    /// The IPv4 address of the container `name` in the network of the Mac, like `192.168.64.5`.
    public func address(name: String) async -> String? {
        guard let result = try? await runner.run(Self.tool, ["inspect", name]), result.succeeded,
              let data = result.output.data(using: .utf8),
              let items = (try? JSONSerialization.jsonObject(with: data)) as? [[String: Any]],
              let status = items.first?["status"] as? [String: Any],
              let networks = status["networks"] as? [[String: Any]],
              let address = networks.first?["ipv4Address"] as? String else { return nil }
        return address.split(separator: "/").first.map(String.init)
    }
}
