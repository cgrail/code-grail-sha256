import AppKit
import SwiftUI
import WorkspaceCore

/// The last 3 network connections of a container, the number of blocked connections, and the forwarded ports.
struct NetworkCard: View {
    @Environment(\.theme) private var theme
    /// The connections, the most recent first, or `nil` when the firewall is off.
    let connections: [NetworkConnection]?
    let ports: [PortForward]
    let showAll: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            CardHeader("Network", systemImage: "globe") { ShowAllButton(action: showAll) }
            if let connections {
                let blocked = connections.filter { !$0.isAllowed }.reduce(0) { $0 + $1.count }
                HStack {
                    Text("Recent connections")
                    Spacer()
                    Text("\(blocked) blocked")
                        .foregroundStyle(blocked > 0 ? theme.danger : Color.secondary)
                        .help("Connections that the firewall blocked")
                }
                .foregroundStyle(.secondary)
                if connections.isEmpty {
                    Text("No connections yet.").foregroundStyle(.secondary)
                }
                ForEach(connections.prefix(3)) { row($0) }
            } else {
                Text("The firewall is off, so there is no network log.").foregroundStyle(.secondary)
            }
            if !ports.isEmpty {
                Divider()
                ForEach(ports) { port in
                    HStack {
                        Label("Port \(port.containerPort)", systemImage: "powerplug")
                        Spacer()
                        Button {
                            if let url = URL(string: "http://localhost:\(port.hostPort)") { NSWorkspace.shared.open(url) }
                        } label: {
                            Label("localhost:\(port.hostPort)", systemImage: "arrow.up.forward.square")
                        }
                        .buttonStyle(.link)
                        .help("Open the server in the container in the browser")
                    }
                }
            }
        }
        .card()
    }

    private func row(_ connection: NetworkConnection) -> some View {
        HStack(spacing: 8) {
            Image(systemName: connection.isAllowed ? "checkmark.circle" : "xmark.circle")
                .foregroundStyle(connection.isAllowed ? theme.success : theme.danger)
                .help(connection.isAllowed ? "Allowed" : "Blocked")
            Text(connection.host ?? connection.address).lineLimit(1).help(connection.address)
            Text(":\(String(connection.port))").foregroundStyle(.secondary)
            Spacer()
            if let lastSeen = connection.lastSeen {
                Text(lastSeen, format: .relative(presentation: .numeric, unitsStyle: .abbreviated)).foregroundStyle(.secondary)
            }
        }
    }
}
