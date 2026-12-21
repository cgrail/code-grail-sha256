import SwiftUI
import WorkspaceCore

/// The hosts that the container of `path` connects to, from the log of its firewall, the most recent first.
struct NetworkView: View {
    @Environment(\.theme) private var theme
    @Environment(AppModel.self) private var model
    let path: String
    @State private var connections: [NetworkConnection] = []
    /// The owner of each address without a host name. An empty owner marks a failed lookup.
    @State private var owners: [String: String] = [:]
    /// Network Access of the project changed. The firewall reads its hosts when the container starts.
    @State private var needsRestart = false
    @State private var selection = Set<NetworkConnection.ID>()

    var body: some View {
        Group {
            if let projectPath = model.snapshot?.target(withPath: path)?.projectPath,
               !model.settings.containerSettings(projectPath: projectPath).firewallEnabled {
                ContentUnavailableView("The Firewall Is Off", systemImage: "network",
                                       description: Text("The firewall writes the network log. Select Limited in Network Access of the Sandbox card, and restart the editor."))
            } else if connections.isEmpty {
                ContentUnavailableView("No Connections Yet", systemImage: "network",
                                       description: Text("New connections of the container show here."))
            } else {
                TimelineView(.periodic(from: .now, by: 15)) { context in
                    Table(connections, selection: $selection) {
                        TableColumn("Status") { connection in
                            Label(connection.isAllowed ? "Allowed" : "Blocked",
                                  systemImage: connection.isAllowed ? "checkmark.circle" : "xmark.octagon")
                                .foregroundStyle(connection.isAllowed ? Color.secondary : theme.danger)
                        }
                        .width(100)
                        TableColumn("Time") { connection in
                            if let lastSeen = connection.lastSeen {
                                Text(Age.text(of: lastSeen, now: context.date))
                                    .help(lastSeen.formatted(date: .abbreviated, time: .standard))
                            }
                        }
                        .width(110)
                        TableColumn("Host") { Text($0.host ?? $0.address).help($0.address) }
                        TableColumn("About") { connection in
                            let owner = owners[connection.address].flatMap { $0.isEmpty ? nil : "Network of \($0). " } ?? ""
                            let about = connection.host.map { KnownHosts.about($0) ?? "" } ?? owner + "No host name in the log."
                            Text(about).foregroundStyle(.secondary).help(about)
                        }
                        TableColumn("Port") { Text(String($0.port)).monospacedDigit() }.width(60)
                        TableColumn("Connections") { Text(String($0.count)).monospacedDigit() }.width(90)
                        TableColumn("Firewall") { connection in
                            if let change = FirewallChange.change(for: connection, extraAllowedHosts: access?.hosts ?? []) {
                                Button(change.title) { apply(change) }.help(change.help)
                            }
                        }
                        .width(80)
                    }
                    .contextMenu(forSelectionType: NetworkConnection.ID.self) { ids in
                        // shortcut: one row only; apply to all selected rows if people select several.
                        if ids.count == 1, let connection = connections.first(where: { ids.contains($0.id) }),
                           let change = FirewallChange.change(for: connection, extraAllowedHosts: access?.hosts ?? []) {
                            Button(change.title + " " + (connection.host ?? connection.address)) { apply(change) }
                        }
                    }
                }
                .safeAreaInset(edge: .top) {
                    if needsRestart, let target = model.snapshot?.target(withPath: path) {
                        HStack {
                            Text("The firewall uses the changed hosts when the editor starts again.")
                            Spacer()
                            Button("Restart Editor") {
                                needsRestart = false
                                model.restartEditor(for: target)
                            }
                        }
                        .padding(8)
                        .background(.bar)
                    }
                }
            }
        }
        .background(.background)
        .task(id: path) {
            while !Task.isCancelled {
                if let latest = await model.connections(path: path) {
                    connections = latest
                    for address in Set(connections.filter { $0.host == nil }.map(\.address)) where owners[address] == nil {
                        owners[address] = await AddressOwner.lookUp(address) ?? ""
                    }
                }
                try? await Task.sleep(for: .seconds(3))
            }
        }
    }

    /// The network access of the project of the folder, or `nil` when the folder is not in a project.
    private var access: ContainerEnvironment? {
        model.snapshot?.target(withPath: path).map {
            model.settings.networkAccess(projectPath: $0.projectPath, name: ($0.projectPath as NSString).lastPathComponent)
        }
    }

    private func apply(_ change: FirewallChange) {
        guard var access, let projectPath = model.snapshot?.target(withPath: path)?.projectPath else { return }
        access.hosts = change.applied(to: access.hosts)
        model.settings.setNetworkAccess(access, projectPath: projectPath)
        needsRestart = true
    }
}

extension AppModel {
    /// The connections of the container of `path`, the most recent first, or `nil` while it has no container.
    func connections(path: String) async -> [NetworkConnection]? {
        guard let name = sessions[path]?.containerName,
              let output = await containers.output(containerName: name) else { return nil }
        return NetworkLog.connections(in: output)
    }
}

private extension FirewallChange {
    var title: String {
        switch self {
        case .allow: return "Allow"
        case .block: return "Block"
        }
    }

    var help: String {
        switch self {
        case .allow(let name): return "Add \(name) to the allowed hosts in the settings"
        case .block(let name): return "Remove \(name) from the allowed hosts in the settings"
        }
    }
}
