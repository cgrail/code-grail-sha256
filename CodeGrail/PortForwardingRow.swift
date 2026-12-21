import AppKit
import SwiftUI
import WorkspaceCore

/// **Port Forwarding** in the **Sandbox** card of a folder: a table with each port of the container and its port on the Mac.
/// The app adds the servers that it finds. A row that the user adds stays also without a server, and has a trash button.
struct PortForwardingRow: View {
    @Environment(\.theme) private var theme
    @Environment(AppModel.self) private var model
    /// The folder of the container.
    let path: String
    @State private var containerPort = ""
    @State private var macPort = ""

    private var mappings: [PortMapping] { model.settings.portMappings[path] ?? [] }
    private var newMapping: PortMapping? { PortMapping.from(container: containerPort, mac: macPort) }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "powerplug").foregroundStyle(.secondary)
                Text("Port Forwarding").foregroundStyle(.secondary)
            }
            .help("When a server starts in the container, the app forwards its port to the same port on the Mac. If that port is busy, the app uses a free port until the port is free again.")
            Grid(alignment: .leading, horizontalSpacing: 24, verticalSpacing: 6) {
                GridRow {
                    Text("Container").gridColumnAlignment(.trailing)
                    Text("Mac")
                    Color.clear.frame(width: 1, height: 1)
                }
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
                let rows = PortRow.rows(forwards: model.sessions[path]?.ports ?? [], mappings: mappings)
                if rows.isEmpty {
                    GridRow {
                        Text("No servers yet").foregroundStyle(.secondary).gridCellColumns(3)
                    }
                }
                ForEach(rows) { row in
                    GridRow {
                        Text(String(row.containerPort)).monospacedDigit()
                        macCell(row)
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
                GridRow {
                    TextField("Container port", text: $containerPort, prompt: Text("3000"))
                        .frame(width: 90)
                    HStack {
                        TextField("Port on the Mac", text: $macPort, prompt: Text("Same"))
                            .frame(width: 90)
                        Button("Add") { add() }
                            .disabled(newMapping == nil)
                    }
                    Color.clear.frame(width: 1, height: 1)
                }
                .labelsHidden()
                .onSubmit { add() }
                .help("Forward a port also before a server listens on it. Leave the port on the Mac empty for the same port.")
            }
        }
    }

    @ViewBuilder
    private func macCell(_ row: PortRow) -> some View {
        if let hostPort = row.hostPort {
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
            Text("localhost:\(String(row.mapping?.hostPort ?? row.containerPort))")
                .foregroundStyle(.secondary)
                .help("The app forwards this port when the container runs")
        }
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
