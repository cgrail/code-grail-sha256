import SwiftUI
import WorkspaceCore

/// Where VS Code and the terminal run: in a container, in a VM or on the Mac. Each option shows how secure it is
/// and its system. **Show More** shows what it costs and what it protects. Below, the network of the project.
/// The page of a project selects for all its folders, the overview of a folder for this folder.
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
    /// The options of the card. A group has no VM.
    var runtimes: [FolderRuntime] = [.container, .vm, .mac]
    let select: (FolderRuntime) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            CardHeader("Sandbox", systemImage: "lock.shield") { EmptyView() }
            Text(intro)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(alignment: .top, spacing: 12) {
                ForEach(runtimes, id: \.self) { runtime in
                    option(runtime, isSelected: runtime == selected)
                }
            }
            // All options get the height of the longest one.
            .fixedSize(horizontal: false, vertical: true)
            Button(showsMore ? "Show Less" : "Show More", systemImage: showsMore ? "chevron.up" : "chevron.down") {
                withAnimation(.snappy) { showsMore.toggle() }
            }
            .buttonStyle(.borderless)
            .frame(maxWidth: .infinity)
            .help("Show or hide the disk, memory and start time of each option, and what it protects.")
            if selected == .container {
                Divider()
                if model.containerToolMissing { ContainerToolMissingNotice() }
                NetworkAccessRow(projectPath: projectPath)
                if let folderPath {
                    Divider()
                    PortForwardingRow(path: folderPath)
                }
            }
            if selected == .vm {
                Divider()
                if model.tartMissing { TartMissingNotice() }
                if model.macFirewallBlocks(projectPath: projectPath) { MacFirewallNotice(projectPath: projectPath) }
                vmImage
                vmFirewall
            }
            if selected != .mac {
                Divider()
                autoStart
                memory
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

    /// The memory of the containers and VMs of the project.
    private var memory: some View {
        Stepper("Memory: \(model.settings.memoryGB(projectPath: projectPath)) GB",
                value: Binding(get: { model.settings.memoryGB(projectPath: projectPath) },
                               set: { model.settings.setMemoryGB($0, projectPath: projectPath) }),
                in: AppSettings.memoryRangeGB)
            .help("The memory of each container and VM of the project. A container or VM gets it when it starts again.")
    }

    /// The macOS version and edition of the VMs of the project, with the size of the download.
    private var vmImage: some View {
        Picker("macOS", selection: Binding(get: { model.settings.vmImage(projectPath: projectPath) },
                                           set: { pendingImage = $0 })) {
            ForEach(VMImage.all) { Text("\($0.title) · \($0.downloadGB) GB").tag($0) }
        }
        .fixedSize()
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

    /// Good, so-so and bad values get the colors of success, warning and danger.
    private enum Level { case good, fair, poor }

    private struct Facts {
        let icon: String
        let title: String
        let rating: String
        let color: Color
        /// The system that the programs run on.
        let system: String
        let factors: [(name: String, value: String, level: Level)]
        /// What the option protects (`true`) and what not (`false`), for **Show More**.
        let points: [(Bool, String)]
    }

    private func facts(_ runtime: FolderRuntime) -> Facts {
        let image = model.settings.vmImage(projectPath: projectPath)
        return switch runtime {
        case .container:
            // The image of `ImageFiles` is based on node:22-bookworm-slim.
            Facts(icon: "shippingbox", title: "Container", rating: "Most secure", color: theme.success,
                  system: "Debian 12 Linux, lightweight",
                  factors: [("Disk", "About 0.5 GB", .good), ("Memory", "Only its programs", .good),
                            ("Overhead", "Small", .good), ("Start", "Seconds", .good)],
                  points: [(true, "Sees only its folder. Your other files and projects stay safe."),
                           (true, "The firewall lets it reach only the hosts of its environment."),
                           (true, "Keeps your Mac clean: Python packages, Node runtimes, Java compilers and other tools stay in the container."),
                           (true, "A mistake breaks only the container. Restart it to get a clean one."),
                           (false, "Linux only: no Xcode.")])
        case .vm:
            Facts(icon: "macwindow", title: "macOS VM", rating: "Secure", color: theme.accent,
                  system: image.title + ", in Tart",
                  factors: [("Disk", "About \(image.downloadGB * 6 / 5) GB", .poor), ("Memory", "All of macOS", .fair),
                            ("Overhead", "A second macOS", .fair), ("Start", "About a minute", .fair)],
                  points: [(true, "Sees only its folder. Your other files and projects stay safe."),
                           (true, "Keeps your Mac clean: the tools that you install stay in the VM."),
                           image.edition == .xcode ? (true, "macOS with Xcode, for builds of apps for Apple devices.")
                               : (true, "macOS with Homebrew. Select the edition with Xcode for builds of apps for Apple devices."),
                           model.settings.vmFirewall(projectPath: projectPath)
                               ? (true, "The firewall on the Mac lets it reach only the hosts of its environment.")
                               : (false, "No firewall: it can reach any host and your local network."),
                           (false, "The first start downloads \(image.downloadGB) GB. Each VM needs more memory than a container.")])
        case .mac:
            Facts(icon: "laptopcomputer", title: "Mac", rating: "Not secure", color: theme.danger,
                  system: "Your macOS, without a sandbox",
                  factors: [("Disk", "None", .good), ("Memory", "None extra", .good),
                            ("Overhead", "None", .good), ("Start", "At once", .good)],
                  points: [(false, "Agents and scripts can read, change and delete all your files, also your keys and other projects."),
                           (false, "One wrong command can destroy important data."),
                           (false, "No firewall: it can send your data to any host."),
                           (false, "Packages, runtimes and compilers install on your Mac and stay there.")])
        }
    }

    private func color(_ level: Level) -> Color {
        switch level {
        case .good: theme.success
        case .fair: theme.warning
        case .poor: theme.danger
        }
    }

    private func option(_ runtime: FolderRuntime, isSelected: Bool) -> some View {
        let facts = facts(runtime)
        // A selected Mac shows the color of danger, so that it does not look safe.
        let border: AnyShapeStyle = !isSelected ? AnyShapeStyle(.separator) : runtime == .mac ? AnyShapeStyle(theme.danger) : AnyShapeStyle(.tint)
        return Button { select(runtime) } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Image(systemName: facts.icon).foregroundStyle(facts.color)
                    Text(facts.title).fontWeight(.semibold)
                    if runtime == projectRuntime {
                        Text("Project").font(.caption).chip()
                            .help("The project runs its folders here.")
                    }
                    Spacer()
                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(isSelected ? border : AnyShapeStyle(.tertiary))
                }
                HStack(spacing: 8) {
                    Label(facts.rating, systemImage: runtime == .mac ? "exclamationmark.triangle.fill" : "lock.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(facts.color)
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(facts.color.opacity(0.12), in: Capsule())
                        .fixedSize()
                    Text(facts.system).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                if showsMore {
                    Divider()
                    Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 3) {
                        ForEach(facts.factors, id: \.name) { factor in
                            GridRow {
                                Text(factor.name).foregroundStyle(.secondary)
                                HStack(spacing: 5) {
                                    Circle().fill(color(factor.level)).frame(width: 6, height: 6)
                                    Text(factor.value).lineLimit(1)
                                }
                            }
                        }
                    }
                    .font(.callout)
                    Divider()
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(facts.points, id: \.1) { good, text in
                            Label {
                                Text(text).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                            } icon: {
                                Image(systemName: good ? "checkmark" : "xmark")
                                    .foregroundStyle(good ? theme.success : theme.danger)
                            }
                            .font(.callout)
                        }
                    }
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(isSelected ? (runtime == .mac ? AnyShapeStyle(theme.danger.opacity(0.08)) : AnyShapeStyle(.tint.opacity(0.08)))
                                   : AnyShapeStyle(.clear),
                        in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(border, lineWidth: isSelected ? 2 : 1))
            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
