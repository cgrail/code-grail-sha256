import SwiftUI
import WorkspaceCore

/// The disk space of projects: their folders and the data of their containers, with buttons that delete that data.
/// With `showsUnused`, a last row shows the data of folders that are gone, for example of removed worktrees.
struct DiskSpaceCard: View {
    @Environment(AppModel.self) private var model
    let projects: [Project]
    var showsUnused = false
    @State private var usage: WorkspaceDiskUsage?
    @State private var reloads = 0
    /// The volumes that the confirmation dialog asks to delete.
    @State private var toDelete: [String] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            CardHeader("Disk Space", systemImage: "internaldrive") { EmptyView() }
            if let usage {
                Grid(alignment: .leading, horizontalSpacing: 20, verticalSpacing: 10) {
                    GridRow {
                        Text("Project")
                        Text("Folders").gridColumnAlignment(.trailing)
                        Text("Container data").gridColumnAlignment(.trailing)
                    }
                    .foregroundStyle(.secondary)
                    ForEach(projects) { project in
                        let projectUsage = usage.projects[project.path]
                        let deletable = projectUsage?.deletableVolumes(of: project, running: Set(model.sessions.keys)) ?? []
                        row(project.name, folders: projectUsage?.folders, data: projectUsage?.volumesTotal ?? 0, deletable: deletable)
                    }
                    if showsUnused && !usage.unusedVolumes.isEmpty {
                        row("Folders that are gone", folders: nil, data: usage.unusedVolumes.values.reduce(0, +),
                            deletable: usage.unusedVolumes.keys.sorted())
                    }
                }
                .monospacedDigit()
            } else {
                ProgressView().controlSize(.small)
            }
        }
        .card()
        .task(id: projects.map { "\($0.path) \($0.worktrees.count)" } + [String(reloads)]) {
            usage = await DiskUsage(runner: model.runner).usage(of: projects)
        }
        .confirmationDialog("Delete the container data of \(toDelete.count) folders?",
                            isPresented: Binding(get: { !toDelete.isEmpty }, set: { if !$0 { toDelete = [] } })) {
            Button("Delete Container Data", role: .destructive) { [toDelete] in
                Task {
                    do {
                        try await DiskUsage(runner: model.runner).deleteVolumes(named: toDelete)
                    } catch {
                        model.errorMessage = error.localizedDescription
                    }
                    reloads += 1
                }
            }
        } message: {
            Text("VS Code loses the open files, the layout and the terminal history of these folders. The files of the projects stay. The data of running containers stays.")
        }
    }

    private func row(_ name: String, folders: Int64?, data: Int64, deletable: [String]) -> some View {
        GridRow {
            Text(name).fontWeight(.medium).lineLimit(1)
            Text(folders.map(Self.text) ?? "")
            Text(Self.text(data))
            Button("Delete Container Data…") { toDelete = deletable }
                .disabled(deletable.isEmpty)
                .help("Delete the data of the containers that do not run. The editor makes new data at the next start.")
        }
    }

    private static func text(_ bytes: Int64) -> String { bytes.formatted(.byteCount(style: .file)) }
}
