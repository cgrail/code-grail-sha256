import SwiftUI
import WorkspaceCore

/// The choice of a container, a VM or the Mac. Each option shows how secure it is and its system.
/// **Show More** shows what it costs and what it protects. The **Sandbox** card, the page of a project and **New Worktree** show it.
struct SandboxOptions: View {
    @Environment(\.theme) private var theme
    @Environment(AppModel.self) private var model
    @AppStorage("sandboxShowsMore") private var showsMore = false
    /// The project of the image and the firewall of the VM.
    let projectPath: String
    let selected: FolderRuntime
    /// The default runtime of the project, which gets a mark. `nil` for no mark.
    var projectRuntime: FolderRuntime?
    let select: (FolderRuntime) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                ForEach([FolderRuntime.container, .vm, .mac], id: \.self) { runtime in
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
            .help("Show or hide the disk, memory and start time of each option, and what it protects. For a container, also its Linux system and tools.")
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
            Facts(icon: "shippingbox", title: "Container", rating: "Most secure", color: theme.success,
                  system: model.settings.linuxSystem(projectPath: projectPath).title + ", lightweight Linux",
                  factors: [("Disk", "About 0.8 GB", .good), ("Memory", "Only its programs", .good),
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
                    Text(facts.title).fontWeight(.semibold).fixedSize()
                    if runtime == projectRuntime {
                        Text("Default").font(.caption).chip()
                            .help("The default sandbox for new worktrees of the project")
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
