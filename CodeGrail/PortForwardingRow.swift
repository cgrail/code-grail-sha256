import AppKit
import SwiftUI
import WorkspaceCore

/// **Port Forwarding** in the **Sandbox** card of a folder: the ports that the Mac forwards to the container,
/// with a link for each, and the ports that the user sets, like `3000:4000`. Return applies them.
struct PortForwardingRow: View {
    @Environment(AppModel.self) private var model
    /// The folder of the container.
    let path: String
    @State private var text = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "powerplug").foregroundStyle(.secondary)
                Text("Port Forwarding").foregroundStyle(.secondary)
                let ports = model.sessions[path]?.ports ?? []
                if ports.isEmpty {
                    Text("No servers yet").help("When a server starts in the container, the app forwards its port to the Mac.")
                }
                ForEach(ports) { port in
                    Button {
                        if let url = URL(string: "http://localhost:\(String(port.hostPort))") { NSWorkspace.shared.open(url) }
                    } label: {
                        Label(port.hostPort == port.containerPort ? "localhost:\(String(port.hostPort))"
                              : "\(String(port.containerPort)) → localhost:\(String(port.hostPort))",
                              systemImage: "arrow.up.forward.square")
                    }
                    .buttonStyle(.link)
                    .help("Open the server on port \(String(port.containerPort)) of the container in the browser")
                }
                Spacer()
            }
            TextField("Port Forwarding", text: $text, prompt: Text("Ports to forward also without a server, like 3000, 3000:4000"))
                .labelsHidden()
                .onAppear { text = PortMapping.text(model.settings.portMappings[path] ?? []) }
                .onChange(of: model.settings.portMappings[path]) { _, mappings in text = PortMapping.text(mappings ?? []) }
                .onSubmit {
                    let mappings = PortMapping.parse(text)
                    model.settings.portMappings[path] = mappings.isEmpty ? nil : mappings
                    text = PortMapping.text(mappings)
                }
                .help("Ports that the Mac forwards also before a server listens on them. 3000:4000 forwards port 3000 of the container to port 4000 on the Mac. Press Return to apply.")
        }
    }
}
