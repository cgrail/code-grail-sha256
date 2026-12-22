import SwiftUI
import WorkspaceCore

/// The disk space of projects: their folders and the data of their containers.
/// A click on a project shows **Folder Sizes** of its main checkout. **Clean Up…** deletes the data of the containers that do not run, and runs `git gc` in the project.
/// With `showsUnused`, a last row shows the data of folders that are gone, for example of removed worktrees,
/// and a row shows the macOS images that Tart downloaded for the VMs.
struct DiskSpaceCard: View {
    @Environment(AppModel.self) private var model
    let projects: [Project]
    var showsUnused = false
    /// `nil` until the first measurement ends. Until then, **Home** shows the last sizes without the clean up:
    /// a folder that was gone can be back.
    @State private var usage: WorkspaceDiskUsage?
    @State private var isLoading = false
    @State private var asksToDeleteImages = false
    @State private var reloads = 0
    /// The clean up that the confirmation dialog asks for.
    @State private var request: CleanUp?
    /// The rows whose clean up runs, by name.
    @State private var running: Set<String> = []

    /// `project` is `nil` for the folders that are gone: then only their container data goes.
    private struct CleanUp {
        let name: String
        let project: Project?
        let volumes: [String]
    }

    var body: some View {
        let shown = usage ?? (showsUnused ? model.home.disk : nil)
        VStack(alignment: .leading, spacing: 12) {
            CardHeader("Disk Space", systemImage: "internaldrive") {
                if isLoading, shown != nil { ProgressView().controlSize(.small) }
            }
            if let usage = shown {
                Grid(alignment: .leading, horizontalSpacing: 20, verticalSpacing: 10) {
                    GridRow {
                        Text("Project")
                        Text("Folders").gridColumnAlignment(.trailing)
                        Text("Container data").gridColumnAlignment(.trailing)
                    }
                    .foregroundStyle(.secondary)
                    ForEach(projects) { project in
                        let projectUsage = usage.projects[project.path]
                        let volumes = projectUsage?.deletableVolumes(of: project, running: Set(model.sessions.keys)) ?? []
                        row(CleanUp(name: project.name, project: project, volumes: volumes),
                            folders: projectUsage?.folders, data: projectUsage?.volumesTotal)
                    }
                    if showsUnused && !usage.unusedVolumes.isEmpty {
                        row(CleanUp(name: "Folders that are gone", project: nil, volumes: usage.unusedVolumes.keys.sorted()),
                            folders: nil, data: usage.unusedVolumes.values.reduce(0, +))
                    }
                    if showsUnused, let imageBytes = usage.imageBytes, imageBytes > 0 { imagesRow(imageBytes) }
                }
                .monospacedDigit()
            } else {
                ProgressView().controlSize(.small)
            }
        }
        .card()
        .task(id: projects.map { "\($0.path) \($0.worktrees.count)" } + [String(model.snapshot == nil), String(reloads)]) {
            guard model.snapshot != nil else { return }
            isLoading = true
            var measured = await DiskUsage(runner: model.runner).usage(of: projects)
            if showsUnused { measured.imageBytes = await model.vms.imageCacheBytes() }
            guard !Task.isCancelled else { return }
            usage = measured
            if showsUnused { model.home.disk = measured }
            isLoading = false
        }
        .confirmationDialog("Delete the macOS images?", isPresented: $asksToDeleteImages) {
            Button("Delete Images", role: .destructive) { deleteImages() }
        } message: {
            Text("The VMs keep their disks. The next new VM downloads its image again.")
        }
        .confirmationDialog(request.map(title) ?? "", isPresented: Binding(get: { request != nil }, set: { if !$0 { request = nil } })) {
            if let request {
                Button(request.project == nil ? "Delete Container Data" : "Clean Up", role: .destructive) { cleanUp(request) }
            }
        } message: {
            if let request { Text(message(request)) }
        }
    }

    private func row(_ cleanUp: CleanUp, folders: Int64?, data: Int64?) -> some View {
        GridRow {
            if let project = cleanUp.project {
                Button { model.folderSizesPath = project.mainCheckout.path } label: {
                    HStack(spacing: 6) {
                        Text(cleanUp.name).fontWeight(.medium).lineLimit(1)
                        Image(systemName: "chevron.right").imageScale(.small).foregroundStyle(.tertiary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Show the folder sizes of \(project.name)")
            } else {
                Text(cleanUp.name).fontWeight(.medium).lineLimit(1)
            }
            Text(folders.map(Self.text) ?? "")
            Text(data.map(Self.text) ?? "")
            if running.contains(cleanUp.name) {
                ProgressView().controlSize(.small)
            } else {
                Button(cleanUp.project == nil ? "Delete Container Data…" : "Clean Up…") { request = cleanUp }
                    .disabled(usage == nil || cleanUp.project == nil && cleanUp.volumes.isEmpty)
                    .help(cleanUp.project == nil
                          ? "Delete the container data of the folders that are not in the workspace anymore."
                          : "Delete the data of the containers that do not run, and pack the git objects of the project.")
            }
        }
    }

    /// All VMs share one download of each image, so the images count once here.
    private func imagesRow(_ bytes: Int64) -> some View {
        GridRow {
            Text("macOS images").fontWeight(.medium).lineLimit(1)
            Text("")
            Text(Self.text(bytes))
            if running.contains("images") {
                ProgressView().controlSize(.small)
            } else {
                Button("Delete…") { asksToDeleteImages = true }
                    .disabled(usage == nil)
                    .help("Delete the macOS images that Tart downloaded. All VMs of an image share one download.")
            }
        }
    }

    private func deleteImages() {
        running.insert("images")
        Task {
            do {
                try await model.vms.deleteImageCache()
            } catch {
                model.errorMessage = error.localizedDescription
            }
            running.remove("images")
            reloads += 1
        }
    }

    private func title(_ cleanUp: CleanUp) -> String {
        cleanUp.project == nil ? "Delete the container data of \(cleanUp.volumes.count) folders?" : "Clean up \(cleanUp.name)?"
    }

    private func message(_ cleanUp: CleanUp) -> String {
        let data = "VS Code loses the open files, the layout and the terminal history of \(cleanUp.volumes.count) folders. The data of running containers stays."
        guard cleanUp.project != nil else { return data }
        return "git gc packs the git objects and removes the objects that no branch uses. " + (cleanUp.volumes.isEmpty ? "" : data)
    }

    private func cleanUp(_ cleanUp: CleanUp) {
        running.insert(cleanUp.name)
        Task {
            let disk = DiskUsage(runner: model.runner)
            do {
                try await disk.deleteVolumes(named: cleanUp.volumes)
                if let project = cleanUp.project { try await disk.collectGarbage(in: project) }
            } catch {
                model.errorMessage = error.localizedDescription
            }
            running.remove(cleanUp.name)
            reloads += 1
        }
    }

    private static func text(_ bytes: Int64) -> String { bytes.formatted(.byteCount(style: .file)) }
}
