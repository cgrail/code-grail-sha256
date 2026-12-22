import Foundation
import WorkspaceCore

/// The clones from GitHub that run or failed.
extension AppModel {
    var selectedClone: ProjectClone? { clones.first { $0.id == selectedPath } }

    /// The folders that **Clone from GitHub** and **Home** do not offer: the projects and the clones.
    var clonedPaths: [String] { (snapshot?.projects ?? home.projects).map(\.path) + clones.map(\.path) }

    /// Clones a GitHub repository into the workspace folder and selects the row of the clone in the sidebar.
    func cloneProject(_ repository: GitHubRepository, options: CloneOptions) {
        guard let root = workspaceRootPath else { return }
        let clone = ProjectClone(repository: repository, options: options, rootPath: root,
                                 logPath: LogFile.create(name: "clone-" + repository.name))
        if let index = clones.firstIndex(where: { $0.id == clone.id }) {
            guard case .failed = clones[index].state else { return selectedPath = clone.id }
            clones.remove(at: index)
        }
        clones.append(clone)
        selectedPath = clone.id
        Task {
            do {
                try await gitHub.clone(repository, rootPath: root,
                                       folderExists: { FileManager.default.fileExists(atPath: $0) },
                                       onOutput: { text in
                    LogFile.append(text, to: clone.logPath)
                    DispatchQueue.main.async { MainActor.assumeIsolated { self.updateClone(clone.id) { $0.log.append(text) } } }
                })
                await finishClone(clone)
            } catch {
                updateClone(clone.id) { $0.fail(error) }
            }
        }
    }

    /// Shows the new project in place of its clone. The selection moves only when the clone is still selected.
    func finishClone(_ clone: ProjectClone) async {
        // Before the selection, which starts the editor of the project.
        settings.apply(clone.options, projectPath: clone.path)
        updateClone(clone.id) { $0.state = .finished }
        await refresh()
        clones.removeAll { $0.id == clone.id }
        if selectedPath == clone.id { selectedPath = clone.path }
    }

    /// Removes the row of a clone that failed. A folder without its large files then shows as a project.
    func removeClone(_ clone: ProjectClone) {
        clones.removeAll { $0.id == clone.id }
        if selectedPath == clone.id { selectedPath = Self.homeSelection }
        Task { await refresh() }
    }

    private func updateClone(_ id: String, _ change: (inout ProjectClone) -> Void) {
        guard let index = clones.firstIndex(where: { $0.id == id }) else { return }
        change(&clones[index])
    }
}
