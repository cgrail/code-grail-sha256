import AppKit
import SwiftUI
import WorkspaceCore

/// The last 3 network connections of a container, the number of blocked connections, and the forwarded ports.
struct NetworkCard: View {
    @Environment(\.theme) private var theme
    /// The folder of the container, for the ports that the user sets.
    let path: String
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
            Divider()
            if ports.isEmpty {
                Text("No servers yet. When a server starts in the container, the app forwards its port to the Mac.")
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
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
            PortMappingsField(path: path)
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

/// The ports that the user sets for the container of a folder, like `3000:4000`. Return applies them.
private struct PortMappingsField: View {
    @Environment(AppModel.self) private var model
    let path: String
    @State private var text = ""

    var body: some View {
        TextField("Ports", text: $text, prompt: Text("3000, 3000:4000"))
            .onAppear { text = PortMapping.text(model.settings.portMappings[path] ?? []) }
            .onSubmit {
                let mappings = PortMapping.parse(text)
                model.settings.portMappings[path] = mappings.isEmpty ? nil : mappings
                text = PortMapping.text(mappings)
            }
            .help("Ports that the Mac forwards also before a server listens on them. 3000:4000 forwards port 3000 of the container to port 4000 on the Mac. Press Return to apply.")
    }
}
