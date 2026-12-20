import Foundation

/// A named set of network rules for the containers of a project, like `Python` with `pypi.org`.
/// The coding keys are part of the stored settings: do not rename them.
public struct ContainerEnvironment: Codable, Equatable, Hashable, Identifiable, Sendable {
    public enum Network: String, Codable, CaseIterable, Sendable {
        /// The firewall allows the hosts of the settings and of the environment.
        case allowedHosts
        /// No firewall: the container can reach all hosts.
        case full

        public var title: String {
            switch self {
            case .allowedHosts: return "Allowed hosts"
            case .full: return "Full"
            }
        }
    }

    public var id: UUID
    public var name: String
    public var network: Network
    /// Hosts that the firewall allows in addition to the hosts of the settings.
    public var hosts: [String]

    public init(id: UUID = UUID(), name: String, network: Network = .allowedHosts, hosts: [String] = []) {
        self.id = id
        self.name = name
        self.network = network
        self.hosts = hosts
    }

    /// The hosts of a text field, separated by commas, for example `pypi.org, crates.io`.
    public static func hosts(in text: String) -> [String] {
        text.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }
}

extension AppSettings {
    /// The environment of the project, or `nil` for **Default**: the settings as they are.
    public func environment(projectPath: String) -> ContainerEnvironment? {
        environmentIDs[projectPath].flatMap { id in environments.first { $0.id == id } }
    }

    public mutating func setEnvironment(_ id: UUID?, projectPath: String) {
        environmentIDs[projectPath] = id
    }

    /// The settings that a container of the project starts with: the environment adds its hosts,
    /// or turns the firewall off for **Full**. The firewall stays off when the settings turn it off.
    public func containerSettings(projectPath: String) -> AppSettings {
        guard let environment = environment(projectPath: projectPath) else { return self }
        var settings = self
        switch environment.network {
        case .full: settings.firewallEnabled = false
        case .allowedHosts: settings.extraAllowedHosts += environment.hosts.filter { !extraAllowedHosts.contains($0) }
        }
        return settings
    }
}
