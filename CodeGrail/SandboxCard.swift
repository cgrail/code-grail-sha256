import SwiftUI
import WorkspaceCore

/// Where VS Code and the terminal of a folder or a group run, with `SandboxOptions` and the network below.
/// **Show More** also shows the Linux system and the tools of the containers.
/// The switch at the top right sets if the containers and VMs of the project start with a selection. `ContainerCard` has their memory.
struct SandboxCard: View {
    @Environment(\.theme) private var theme
    @Environment(AppModel.self) private var model
    @AppStorage("sandboxShowsMore") private var showsMore = false
    /// The image that waits for the approval to delete the VMs of the project.
    @State private var pendingImage: VMImage?
    /// The project of the firewall switch of its VMs.
    let projectPath: String
    let intro: String
    let selected: FolderRuntime
    /// On the overview of a folder: the runtime of its project, which the card marks.
    var projectRuntime: FolderRuntime?
    /// On the overview of a folder: the folder, for the ports of its container.
    var folderPath: String?
    let select: (FolderRuntime) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            CardHeader("Sandbox", systemImage: "lock.shield") {
                if selected != .mac { autoStart }
            }
            Text(intro)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            SandboxOptions(projectPath: projectPath, selected: selected, projectRuntime: projectRuntime, select: select)
            if selected == .container {
                Divider()
                if model.containerToolMissing { ContainerToolMissingNotice() }
                if showsMore {
                    linuxSystem
                    if let folderPath { ToolsRow(projectPath: projectPath, folderPath: folderPath) }
                }
                NetworkAccessRow(projectPath: projectPath)
                if let folderPath { PortForwardingRow(path: folderPath) }
            }
            if selected == .vm {
                Divider()
                if model.tartMissing { TartMissingNotice() }
                if model.macFirewallBlocks(projectPath: projectPath) { MacFirewallNotice(projectPath: projectPath) }
                vmImage
                vmFirewall
            }
        }
        .card()
    }

    /// If the containers or VMs of the project start when a folder is selected or the app starts.
    private var autoStart: some View {
        let sandbox = selected == .vm ? "VM" : "container"
        return Toggle("Start the \(sandbox) when you select a folder", isOn: Binding(
            get: { model.settings.startsAutomatically(projectPath: projectPath, runtime: selected) },
            set: { model.settings.setStartsAutomatically($0, projectPath: projectPath, runtime: selected) }))
            .help("Also when the app starts. When it is off, start the \(sandbox) with Start. A VM needs more memory and time, so this is off for VMs by default.")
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
            HStack(spacing: 12) {
                Toggle("Firewall for the VMs of the project", isOn: Binding(get: { isOn },
                                                                            set: { model.setVMFirewall($0, projectPath: projectPath) }))
                    .toggleStyle(.switch)
                    .fontWeight(.semibold)
                Spacer()
            }
            if isOn {
                NetworkAccessRow(projectPath: projectPath)
            }
            Text(isOn
                 ? "The VM reaches only your Mac and the hosts of the environment. The agent in the VM cannot turn this off."
                   + (showsMore ? " A proxy in the app on the Mac lets the requests through, and the log of the editor shows the hosts that it blocks. A tool that does not use the proxy cannot reach the internet. A change starts a VM that runs again." : "")
                 : "The VM can reach any host on the internet and in your local network." + (showsMore ? " A change starts a VM that runs again." : ""))
                .font(.callout)
                .foregroundStyle(isOn ? AnyShapeStyle(.secondary) : AnyShapeStyle(theme.warning))
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
