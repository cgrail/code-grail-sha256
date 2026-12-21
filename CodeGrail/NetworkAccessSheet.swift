import SwiftUI
import WorkspaceCore

/// The network of the containers and VMs of a project at a glance, with **Network Access…** to change it.
struct NetworkAccessRow: View {
    @Environment(AppModel.self) private var model
    let projectPath: String
    @State private var editing: ContainerEnvironment?

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "network").foregroundStyle(.secondary)
            Text("Network").foregroundStyle(.secondary)
            Text(summary).lineLimit(1)
            Spacer()
            Button("Network Access…") {
                editing = model.settings.networkAccess(projectPath: projectPath, name: (projectPath as NSString).lastPathComponent)
            }
        }
        .sheet(item: $editing) { access in
            NetworkAccessSheet(access: access, projectName: (projectPath as NSString).lastPathComponent) {
                model.settings.setNetworkAccess($0, projectPath: projectPath)
            }
        }
    }

    private var summary: String {
        guard model.settings.firewallEnabled else { return "Any host: the settings turn the firewall off" }
        guard let access = model.settings.environment(projectPath: projectPath) else { return "Limited to the standard hosts" }
        switch access.network {
        case .full: return "Full: any host"
        case .allowedHosts:
            let count = access.hosts.count
            return "Limited · \(count) \(count == 1 ? "host" : "hosts")" + (access.packageManagers ? " · package managers" : "")
        }
    }
}

/// Which hosts the containers and VMs of a project can reach: **Limited** to a list, or **Full**.
struct NetworkAccessSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var access: ContainerEnvironment
    @State private var hostsText: String
    let projectName: String
    let save: (ContainerEnvironment) -> Void

    init(access: ContainerEnvironment, projectName: String, save: @escaping (ContainerEnvironment) -> Void) {
        _access = State(initialValue: access)
        _hostsText = State(initialValue: access.hosts.joined(separator: "\n"))
        self.projectName = projectName
        self.save = save
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Network Access").font(.title2.weight(.semibold))
                    Text(projectName).foregroundStyle(.secondary)
                }
                Spacer()
                Button("Close", systemImage: "xmark") { dismiss() }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
            }
            Picker("Network", selection: $access.network) {
                ForEach(ContainerEnvironment.Network.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            .labelsHidden()
            Text(access.network == .full
                 ? "The containers and VMs of the project can reach any host. The firewall is off, and the network log stays empty."
                 : "The containers and VMs of the project can reach only the allowed hosts.")
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if access.network == .allowedHosts {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Allowed hosts").fontWeight(.medium)
                    TextEditor(text: $hostsText)
                        .font(.body.monospaced())
                        .scrollContentBackground(.hidden)
                        .padding(8)
                        .frame(height: 120)
                        .background(.quaternary.opacity(0.6), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .overlay(alignment: .topLeading) {
                            if hostsText.isEmpty {
                                Text("pypi.org\n*.example.com").font(.body.monospaced()).foregroundStyle(.tertiary)
                                    .padding(.horizontal, 13).padding(.vertical, 8)
                                    .allowsHitTesting(false)
                            }
                        }
                    Text("One host per line. Use *.example.com to include the subdomains: only the VMs support it, the containers skip it. The hosts of Claude Code, VS Code and the settings are always allowed.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Toggle("Allow package managers", isOn: $access.packageManagers)
                        .toggleStyle(.checkbox)
                        .help("npm, Yarn, pip, Cargo, Go, RubyGems, Maven, Gradle, Swift Package Manager, CocoaPods and Homebrew: "
                              + ContainerEnvironment.packageManagerHosts.joined(separator: ", "))
                }
                .padding(16)
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(.separator))
            }
            HStack {
                Text("It applies when a container or VM of the project starts again.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Done") {
                    access.hosts = ContainerEnvironment.hosts(in: hostsText)
                    save(access)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(24)
        .frame(width: 480)
    }
}
