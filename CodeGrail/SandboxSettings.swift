import SwiftUI
import WorkspaceCore

/// The settings of the container or the VM in the **Sandbox** card. First they show as text. **Edit** shows the controls.
struct SandboxSettings: View {
    @Environment(\.theme) private var theme
    @Environment(AppModel.self) private var model
    let projectPath: String
    /// `.container` or `.vm`.
    let runtime: FolderRuntime
    /// The folder with the version files of the tools and the ports of its container.
    let folderPath: String?
    @State private var isEditing = false
    @State private var detected: [ToolVersion] = []
    /// The image that waits for the approval to delete the VMs of the project.
    @State private var pendingImage: VMImage?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(runtime == .vm ? "VM Settings" : "Container Settings").font(.headline)
                Spacer()
                Button(isEditing ? "Done" : "Edit") { withAnimation(.snappy) { isEditing.toggle() } }
                    .buttonStyle(.link)
                    .help(isEditing ? "Show only the values" : "Change the settings")
            }
            if runtime == .container {
                if model.containerToolMissing { ContainerToolMissingNotice() }
                if isEditing {
                    linuxSystem
                    ToolsRow(projectPath: projectPath, detected: detected)
                } else {
                    SettingRow("Linux", systemImage: "shippingbox") { Text(model.settings.linuxSystem(projectPath: projectPath).title) }
                    SettingRow("Tools", systemImage: "wrench.and.screwdriver", alignment: .top) {
                        Text(model.settings.toolSummary(projectPath: projectPath, detected: detected))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                NetworkAccessRow(projectPath: projectPath, isEditing: isEditing)
                if let folderPath { PortForwardingRow(path: folderPath) }
            } else {
                if model.tartMissing { TartMissingNotice() }
                if model.macFirewallBlocks(projectPath: projectPath) { MacFirewallNotice(projectPath: projectPath) }
                if isEditing {
                    vmImage
                    vmFirewall
                } else {
                    vmSummary
                }
            }
        }
        .task(id: folderPath) { detected = folderPath.map { ToolDetection.versions(in: $0) } ?? [] }
    }

    @ViewBuilder private var vmSummary: some View {
        SettingRow("macOS", systemImage: "macwindow") { Text(model.settings.vmImage(projectPath: projectPath).title) }
        if model.settings.vmFirewall(projectPath: projectPath) {
            SettingRow("Firewall", systemImage: "lock.shield") { Text("On") }
            NetworkAccessRow(projectPath: projectPath, isEditing: false)
        } else {
            SettingRow("Firewall", systemImage: "lock.shield") {
                Text("Off: the VM can reach any host").foregroundStyle(theme.warning)
            }
        }
    }

    /// The Linux system of the containers of the project.
    private var linuxSystem: some View {
        SettingRow("Linux", systemImage: "shippingbox") {
            Picker("Linux", selection: Binding(get: { model.settings.linuxSystem(projectPath: projectPath) },
                                               set: { model.setLinuxSystem($0, projectPath: projectPath) })) {
                ForEach(LinuxSystem.allCases) { Text($0.title).tag($0) }
            }
            .labelsHidden()
            .fixedSize()
        }
        .help("The Linux system of the containers of the project. A change starts a container that runs again. The first start with a system builds its image, which takes some minutes.")
    }

    /// The macOS version and edition of the VMs of the project, with the size of the download.
    private var vmImage: some View {
        SettingRow("macOS", systemImage: "macwindow") {
            Picker("macOS", selection: Binding(get: { model.settings.vmImage(projectPath: projectPath) },
                                               set: { pendingImage = $0 })) {
                ForEach(VMImage.all) { Text("\($0.title) · \($0.downloadGB) GB").tag($0) }
            }
            .labelsHidden()
            .fixedSize()
        }
        .help("The image of the VMs of the project. The edition with Xcode is for builds of apps for Apple devices.")
        .confirmationDialog("Use \(pendingImage?.title ?? "") for the VMs of the project?",
                            isPresented: Binding(get: { pendingImage != nil }, set: { if !$0 { pendingImage = nil } })) {
            Button("Delete the VMs and Use It", role: .destructive) {
                if let pendingImage { model.setVMImage(pendingImage, projectPath: projectPath) }
            }
        } message: {
            Text("The app deletes the VMs of the project, with the tools that you installed in them. Your folders stay. The next start downloads \(pendingImage?.downloadGB ?? 0) GB.")
        }
    }

    /// The firewall of the VMs of the project: the host-only network of Tart and the proxy of the app, and the environment with the allowed hosts.
    private var vmFirewall: some View {
        let isOn = model.settings.vmFirewall(projectPath: projectPath)
        return VStack(alignment: .leading, spacing: 8) {
            SettingRow("Firewall", systemImage: "lock.shield") {
                Toggle("Firewall for the VMs of the project", isOn: Binding(get: { isOn },
                                                                            set: { model.setVMFirewall($0, projectPath: projectPath) }))
                    .toggleStyle(.switch)
                    .labelsHidden()
            }
            if isOn {
                NetworkAccessRow(projectPath: projectPath, isEditing: true)
            }
            Text(isOn
                 ? "The VM reaches only your Mac and the hosts of the environment. The agent in the VM cannot turn this off."
                   + " A proxy in the app on the Mac lets the requests through, and the log of the editor shows the hosts that it blocks. A tool that does not use the proxy cannot reach the internet. A change starts a VM that runs again."
                 : "The VM can reach any host on the internet and in your local network. A change starts a VM that runs again.")
                .font(.callout)
                .foregroundStyle(isOn ? AnyShapeStyle(.secondary) : AnyShapeStyle(theme.warning))
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
