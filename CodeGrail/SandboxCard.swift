import SwiftUI
import WorkspaceCore

/// Where VS Code and the terminal run: in a container, in a VM or on the Mac. Each option tells what it protects.
/// The page of a project selects for all its folders, the overview of a folder for this folder.
struct SandboxCard: View {
    @Environment(\.theme) private var theme
    @Environment(AppModel.self) private var model
    /// The project of the firewall switch of its VMs.
    let projectPath: String
    let intro: String
    let selected: FolderRuntime
    /// On the overview of a folder: the runtime of its project, which the card marks.
    var projectRuntime: FolderRuntime?
    let select: (FolderRuntime) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            CardHeader("Sandbox", systemImage: "lock.shield") { EmptyView() }
            Text(intro)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(alignment: .top, spacing: 12) {
                ForEach([FolderRuntime.container, .vm, .mac], id: \.self) { runtime in
                    option(runtime, isSelected: runtime == selected)
                }
            }
            // All options get the height of the longest one.
            .fixedSize(horizontal: false, vertical: true)
            if selected == .vm {
                Divider()
                vmFirewall
            }
        }
        .card()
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
                if isOn {
                    Picker("Environment", selection: Binding(
                        get: { model.settings.environment(projectPath: projectPath)?.id },
                        set: { model.settings.setEnvironment($0, projectPath: projectPath) })) {
                        Text("Default").tag(UUID?.none)
                        ForEach(model.settings.environments) { Text($0.name).tag(Optional($0.id)) }
                    }
                    .fixedSize()
                    .help("The hosts that the VMs of the project can reach. It applies when the VM starts again.")
                    SettingsLink { Text("Edit Environments…") }
                }
            }
            Text(isOn
                 ? "The VM reaches only your Mac. A proxy in the app lets it reach only the hosts of the environment, and the editor shows the hosts that it blocks in the log. The proxy runs on the Mac, so the agent in the VM cannot turn it off, also with sudo. A tool that does not use the proxy cannot reach the internet. A VM that runs starts again."
                 : "The VM can reach any host on the internet and in your local network. A VM that runs starts again.")
                .font(.callout)
                .foregroundStyle(isOn ? AnyShapeStyle(.secondary) : AnyShapeStyle(theme.warning))
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// An option: its name, how safe it is, and what it protects (check marks) and what not (crosses).
    private func option(_ runtime: FolderRuntime, isSelected: Bool) -> some View {
        let (icon, title, rating, color, points): (String, String, String, Color, [(Bool, String)]) = switch runtime {
        case .container: ("shippingbox", "Container", "Most secure", theme.success, [
            (true, "Sees only its folder. Your other files and projects stay safe."),
            (true, "The firewall lets it reach only the hosts of its environment."),
            (true, "Keeps your Mac clean: Python packages, Node runtimes, Java compilers and other tools stay in the container."),
            (true, "A mistake breaks only the container. Restart it to get a clean one."),
            (false, "Linux only: no Xcode."),
        ])
        case .vm: ("macwindow", "macOS VM", "Secure", theme.accent, [
            (true, "Sees only its folder. Your other files and projects stay safe."),
            (true, "Keeps your Mac clean: the tools that you install stay in the VM."),
            (true, "macOS with Xcode, for builds of apps for Apple devices."),
            model.settings.vmFirewall(projectPath: projectPath)
                ? (true, "The firewall on the Mac lets it reach only the hosts of its environment.")
                : (false, "No firewall: it can reach any host and your local network."),
            (false, "Uses some 50 GB of disk and more memory than a container."),
        ])
        case .mac: ("laptopcomputer", "Mac", "Not secure", theme.danger, [
            (false, "No sandbox: agents and scripts can read, change and delete all your files, also your keys and other projects."),
            (false, "One wrong command can destroy important data."),
            (false, "No firewall: it can send your data to any host."),
            (false, "Packages, runtimes and compilers install on your Mac and stay there."),
        ])
        }
        // A selected Mac shows the color of danger, so that it does not look safe.
        let border: AnyShapeStyle = !isSelected ? AnyShapeStyle(.separator) : runtime == .mac ? AnyShapeStyle(theme.danger) : AnyShapeStyle(.tint)
        return Button { select(runtime) } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Image(systemName: icon).foregroundStyle(color)
                    Text(title).fontWeight(.semibold)
                    if runtime == projectRuntime {
                        Text("Project").font(.caption).chip()
                            .help("The project runs its folders here.")
                    }
                    Spacer()
                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(isSelected ? border : AnyShapeStyle(.tertiary))
                }
                Label(rating, systemImage: runtime == .mac ? "exclamationmark.triangle.fill" : "lock.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(color)
                    .padding(.horizontal, 8).padding(.vertical, 3)
                    .background(color.opacity(0.12), in: Capsule())
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(points, id: \.1) { good, text in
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
