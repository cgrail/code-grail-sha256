import SwiftUI
import WorkspaceCore

/// The network of the containers and VMs of a project at a glance, with **Network Access…** to change it.
struct NetworkAccessRow: View {
    @Environment(AppModel.self) private var model
    let projectPath: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "network").foregroundStyle(.secondary)
            Text("Network").foregroundStyle(.secondary)
            Text(summary).lineLimit(1)
            Spacer()
            Button("Network Access…") { model.networkAccessPath = projectPath }
        }
    }

    private var summary: String {
        guard let access = model.settings.environment(projectPath: projectPath) else { return "Limited to the standard hosts" }
        switch access.network {
        case .full: return "Full: any host"
        case .allowedHosts:
            let count = access.hosts.count
            return "Limited · \(count) \(count == 1 ? "host" : "hosts")" + (access.packageManagers ? " · package managers" : "")
        }
    }
}

/// Which hosts the containers and VMs of a project can reach: **Limited** to a list, or **Full**. Below, the forwarded ports of the folder.
/// A sub view of the overview, with **Back** in the toolbar. Each change saves at once.
struct NetworkAccessView: View {
    @Environment(AppModel.self) private var model
    let projectPath: String
    /// The folder whose container forwards ports, or `nil` for a VM.
    let folderPath: String?
    @State private var access: ContainerEnvironment
    @State private var hostsText: String

    init(projectPath: String, folderPath: String?, access: ContainerEnvironment) {
        self.folderPath = folderPath
        self.projectPath = projectPath
        _access = State(initialValue: access)
        _hostsText = State(initialValue: access.hosts.joined(separator: "\n"))
    }

    var body: some View {
        CardPage {
            HStack(alignment: .top, spacing: 16) {
                PageIcon(systemImage: "network")
                VStack(alignment: .leading, spacing: 8) {
                    Text("Network Access").font(.largeTitle.weight(.bold))
                    Text((projectPath as NSString).lastPathComponent).foregroundStyle(.secondary)
                }
                Spacer()
            }
            .padding(.horizontal, 4)
            VStack(alignment: .leading, spacing: 16) {
                Picker("Network", selection: $access.network) {
                    ForEach(ContainerEnvironment.Network.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                .fixedSize()
                Text(access.network == .full
                     ? "The containers and VMs of the project can reach any host. The firewall is off, and the network log stays empty."
                     : "The containers and VMs of the project can reach only the allowed hosts.")
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                if access.network == .allowedHosts {
                    Divider()
                    Text("Allowed hosts").fontWeight(.medium)
                    TextEditor(text: $hostsText)
                        .font(.body.monospaced())
                        .scrollContentBackground(.hidden)
                        .padding(8)
                        .frame(height: 160)
                        .background(.quaternary.opacity(0.6), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .overlay(alignment: .topLeading) {
                            if hostsText.isEmpty {
                                Text("pypi.org\n*.example.com").font(.body.monospaced()).foregroundStyle(.tertiary)
                                    .padding(.horizontal, 13).padding(.vertical, 8)
                                    .allowsHitTesting(false)
                            }
                        }
                    Text("One host per line. Use *.example.com to include the subdomains: only the VMs support it, the containers skip it. The hosts of Claude Code and VS Code are always allowed.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Toggle("Allow package managers", isOn: $access.packageManagers)
                        .toggleStyle(.checkbox)
                        .help("npm, Yarn, pip, Cargo, Go, RubyGems, Maven, Gradle, Swift Package Manager, CocoaPods and Homebrew: "
                              + ContainerEnvironment.packageManagerHosts.joined(separator: ", "))
                }
            }
            .card()
            Text("The rules apply when a container or VM of the project starts again.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 4)
            if let folderPath { PortForwardingCard(path: folderPath) }
        }
        .onChange(of: hostsText) { access.hosts = ContainerEnvironment.hosts(in: hostsText) }
        .onChange(of: access) { save() }
    }

    /// Saves the change. The first change of an environment that other projects use makes a copy with a new ID.
    private func save() {
        model.settings.setNetworkAccess(access, projectPath: projectPath)
        if let id = model.settings.environment(projectPath: projectPath)?.id, id != access.id { access.id = id }
    }
}
