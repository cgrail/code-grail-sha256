import AppKit
import SwiftUI
import WorkspaceCore

/// The ports of a container and their ports on the Mac in the **Sandbox** card. **Network Access** changes them.
struct PortForwardingRow: View {
    @Environment(AppModel.self) private var model
    /// The folder of the container.
    let path: String

    var body: some View {
        let rows = PortRow.rows(forwards: model.sessions[path]?.ports ?? [], mappings: model.settings.portMappings[path] ?? [],
                                servers: model.sessions[path]?.servers ?? [])
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: "powerplug").foregroundStyle(.secondary)
            Text("Port Forwarding").foregroundStyle(.secondary)
            if rows.isEmpty { Text("No servers yet") }
            Grid(alignment: .leading, horizontalSpacing: 8, verticalSpacing: 6) {
                ForEach(rows) { row in
                    GridRow {
                        Text(String(row.containerPort)).monospacedDigit()
                        Image(systemName: "arrow.right").foregroundStyle(.secondary).accessibilityLabel("to")
                        MacPort(row: row)
                    }
                }
            }
        }
    }
}

/// The port on the Mac of a forwarded port: a link while a server in the container answers on it.
private struct MacPort: View {
    let row: PortRow

    var body: some View {
        if let hostPort = row.hostPort, row.hasServer {
            Button {
                if let url = URL(string: "http://localhost:\(String(hostPort))") { NSWorkspace.shared.open(url) }
            } label: {
                Label("localhost:\(String(hostPort))", systemImage: "arrow.up.forward.square")
            }
            .buttonStyle(.link)
            .help(hostPort == (row.mapping?.hostPort ?? row.containerPort)
                  ? "Open the server on port \(String(row.containerPort)) of the container in the browser"
                  : "Port \(String(row.mapping?.hostPort ?? row.containerPort)) on the Mac is busy. The app uses this port until it is free.")
        } else {
            Text("localhost:\(String(row.hostPort ?? row.mapping?.hostPort ?? row.containerPort))" + (row.hostPort == nil ? "" : " · No server"))
                .foregroundStyle(.secondary)
                .help(row.hostPort == nil ? "The app forwards this port when the container runs"
                      : "No server listens on port \(String(row.containerPort)) of the container. The link shows when it starts.")
        }
    }
}

/// **Port Forwarding** in **Network Access** of a folder: a table with each port of the container and its port on the Mac.
/// The app adds the servers that it finds. A row that the user adds stays also without a server, and has a trash button.
struct PortForwardingCard: View {
    @Environment(\.theme) private var theme
    @Environment(AppModel.self) private var model
    /// The folder of the container.
    let path: String
    @State private var containerPort = ""
    @State private var macPort = ""

    private var mappings: [PortMapping] { model.settings.portMappings[path] ?? [] }
    private var newMapping: PortMapping? { PortMapping.from(container: containerPort, mac: macPort) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            CardHeader("Port Forwarding", systemImage: "powerplug") { EmptyView() }
            Text("When a server starts in the container of \((path as NSString).lastPathComponent), the app forwards its port to the same port on the Mac. If that port is busy, the app uses a free port until the port is free again. A change applies at once, and only to this container.")
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Grid(alignment: .leading, horizontalSpacing: 24, verticalSpacing: 6) {
                GridRow {
                    Text("Container")
                    Text("Mac")
                    Color.clear.frame(width: 1, height: 1)
                }
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
                let rows = PortRow.rows(forwards: model.sessions[path]?.ports ?? [], mappings: mappings,
                                        servers: model.sessions[path]?.servers ?? [])
                if rows.isEmpty {
                    GridRow {
                        Text("No servers yet").foregroundStyle(.secondary).gridCellColumns(3)
                    }
                }
                ForEach(rows) { row in
                    GridRow {
                        Text(String(row.containerPort)).monospacedDigit()
                        MacPort(row: row)
                        if let mapping = row.mapping {
                            Button { remove(mapping) } label: { Image(systemName: "trash") }
                                .buttonStyle(.borderless)
                                .help("Stop forwarding port \(String(row.containerPort)) when no server listens on it")
                                .accessibilityLabel("Remove port \(String(row.containerPort))")
                        } else {
                            Color.clear.frame(width: 1, height: 1)
                        }
                    }
                }
                // The new row has the columns of the rows above: the two ports, then the button in the column of the trash buttons.
                GridRow {
                    TextField("Container port", text: $containerPort, prompt: Text("Port"))
                        .frame(width: 90)
                    TextField("Port on the Mac", text: $macPort, prompt: Text("Same"))
                        .frame(width: 90)
                    Button("Add") { add() }
                        .disabled(newMapping == nil)
                }
                .labelsHidden()
                .onSubmit { add() }
                .help("Forward a port also before a server listens on it. Leave the port on the Mac empty for the same port.")
            }
        }
        .card()
    }

    private func add() {
        guard let mapping = newMapping else { return }
        model.settings.portMappings[path] = mappings.filter { $0.containerPort != mapping.containerPort } + [mapping]
        containerPort = ""
        macPort = ""
    }

    private func remove(_ mapping: PortMapping) {
        let rest = mappings.filter { $0 != mapping }
        model.settings.portMappings[path] = rest.isEmpty ? nil : rest
    }
}
