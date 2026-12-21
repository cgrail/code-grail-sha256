import SwiftUI
import WorkspaceCore

/// The overview of a group: its folders, the sandbox, the container and the network. A group has no git data,
/// so commits and changes show in the overview of each folder.
struct GroupOverview: View {
    @Environment(\.theme) private var theme
    @Environment(AppModel.self) private var model
    let target: EditorTarget
    @State private var connections: [NetworkConnection] = []

    var body: some View {
        CardPage {
            HStack(alignment: .top, spacing: 16) {
                PageIcon(systemImage: "square.stack.3d.up")
                VStack(alignment: .leading, spacing: 8) {
                    // The name and the folders open the same Edit Group.
                    HStack(spacing: 10) {
                        Text(target.name).font(.largeTitle.weight(.bold)).lineLimit(1)
                        Button { model.editGroup(target) } label: { Image(systemName: "pencil") }
                            .buttonStyle(.borderless)
                            .font(.title2)
                            .help("Rename the group")
                            .accessibilityLabel("Edit Group")
                    }
                    FolderLine(path: target.path)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 4)
            Grid(horizontalSpacing: 20, verticalSpacing: 20) {
                GridRow {
                    folders.gridCellColumns(2)
                }
                GridRow {
                    SandboxCard(projectPath: target.projectPath,
                                intro: "Where VS Code, the terminal and the agents of this group run. The folders of the projects keep their own sandbox.",
                                selected: model.settings.runtime(target), folderPath: target.path) { model.setRuntime($0, for: target) }
                        .gridCellColumns(2)
                }
                GridRow {
                    if model.settings.usesContainer(target) {
                        ContainerCard(target: target)
                        NetworkCard(connections: model.settings.containerSettings(projectPath: target.projectPath).firewallEnabled ? connections : nil) {
                            model.terminals.showNetwork(path: target.path, default: model.defaultView(for: target.path))
                        }
                        .frame(width: 400)
                    } else {
                        ContainerCard(target: target).gridCellColumns(2)
                    }
                }
            }
        }
        .task(id: target.path) {
            while !Task.isCancelled {
                connections = await model.connections(path: target.path) ?? []
                try? await Task.sleep(for: .seconds(3))
            }
        }
    }

    /// The folders of the group. A click shows the folder, with its commits and changes.
    private var folders: some View {
        VStack(alignment: .leading, spacing: 12) {
            CardHeader("Folders", systemImage: "folder", count: target.members.count) {
                Button("Edit") { model.editGroup(target) }
                    .buttonStyle(.link)
                    .help("Add or remove folders of the group")
            }
            Text("The folder of the group has a link to each folder. Commit the changes in the folder of each project.")
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if target.members.isEmpty {
                Text("The folders of this group are gone.").foregroundStyle(.secondary)
            }
            ForEach(target.members) { member in
                Button { model.selectedPath = member.path } label: {
                    HStack(spacing: 8) {
                        Image(systemName: member.kind == .mainCheckout ? "folder" : "arrow.triangle.branch")
                            .foregroundStyle(theme.accent)
                        Text(member.name).fontWeight(.medium)
                        if let branch = member.branch { Text(branch).foregroundStyle(.secondary) }
                        Spacer()
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Show this folder")
            }
        }
        .card()
    }
}
