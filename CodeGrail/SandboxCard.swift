import SwiftUI
import WorkspaceCore

/// Where VS Code and the terminal of all folders of a project run: in a container, in a VM or on the Mac.
/// Each option tells what it protects.
struct SandboxCard: View {
    @Environment(\.theme) private var theme
    @Environment(AppModel.self) private var model
    let project: Project

    var body: some View {
        let selected = model.settings.runtime(projectPath: project.path)
        VStack(alignment: .leading, spacing: 12) {
            CardHeader("Sandbox", systemImage: "lock.shield") { EmptyView() }
            Text("Select where VS Code, the terminal and the agents of all folders of this project run, also of new worktrees. An editor that runs starts again in the new place.")
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(alignment: .top, spacing: 12) {
                ForEach([FolderRuntime.container, .vm, .mac], id: \.self) { runtime in
                    option(runtime, isSelected: runtime == selected)
                }
            }
        }
        .card()
    }

    private func option(_ runtime: FolderRuntime, isSelected: Bool) -> some View {
        let (icon, title, text, color): (String, String, String, Color) = switch runtime {
        case .container: ("shippingbox", "Container",
                          "Linux in a container. It sees only its folder, and the firewall lets it reach only the hosts of its environment.",
                          theme.success)
        case .vm: ("macwindow", "macOS VM",
                   "macOS with Xcode in a VM of Tart, for Xcode builds. It sees only its folder, but it can reach any host. The first start downloads some 50 GB.",
                   theme.accent)
        case .mac: ("laptopcomputer", "Mac",
                    "No sandbox. The programs can read and change all your files and reach any host.",
                    theme.warning)
        }
        return Button { model.setRuntime(runtime, for: project) } label: {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Image(systemName: icon).foregroundStyle(color)
                    Text(title).fontWeight(.semibold)
                    Spacer()
                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(isSelected ? AnyShapeStyle(.tint) : AnyShapeStyle(.tertiary))
                }
                Text(text).font(.callout).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(isSelected ? AnyShapeStyle(.tint.opacity(0.08)) : AnyShapeStyle(.clear),
                        in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(isSelected ? AnyShapeStyle(.tint) : AnyShapeStyle(.separator), lineWidth: isSelected ? 2 : 1))
            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
