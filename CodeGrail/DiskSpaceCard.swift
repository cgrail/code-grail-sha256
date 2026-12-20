import SwiftUI
import WorkspaceCore

/// The disk space of a project: its folders and the data of its containers, with a button that deletes that data.
struct DiskSpaceCard: View {
    @Environment(AppModel.self) private var model
    let project: Project
    @State private var usage: ProjectDiskUsage?
    @State private var reloads = 0
    @State private var confirmsDelete = false

    private var deletable: [EditorTarget] {
        usage?.deletableTargets(of: project, running: Set(model.sessions.keys)) ?? []
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            CardHeader("Disk Space", systemImage: "internaldrive") {
                Button("Delete Container Data…") { confirmsDelete = true }
                    .disabled(deletable.isEmpty)
                    .help("Delete the data of the containers that do not run. The editor makes new data at the next start.")
            }
            if let usage {
                LabeledContent("Folders", value: usage.folders.formatted(.byteCount(style: .file)))
                LabeledContent("Container data", value: usage.volumesTotal.formatted(.byteCount(style: .file)))
            } else {
                ProgressView().controlSize(.small)
            }
        }
        .card()
        .task(id: "\(project.path) \(project.worktrees.count) \(reloads)") {
            usage = await DiskUsage(runner: model.runner).usage(of: project)
        }
        .confirmationDialog("Delete the container data of \(deletable.count) folders?", isPresented: $confirmsDelete) {
            Button("Delete Container Data", role: .destructive) {
                Task {
                    do {
                        try await DiskUsage(runner: model.runner).deleteVolumes(of: deletable)
                    } catch {
                        model.errorMessage = error.localizedDescription
                    }
                    reloads += 1
                }
            }
        } message: {
            Text("VS Code loses the open files, the layout and the terminal history of these folders. The files of the project stay. The data of running containers stays.")
        }
    }
}
