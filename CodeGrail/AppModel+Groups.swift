import AppKit
import WorkspaceCore

/// Groups: folders of different projects in one container, one VS Code window and one terminal.
extension AppModel {
    /// Saves a new group of the folders in `paths` and selects it.
    func createGroup(name: String, paths: [String]) {
        let group = FolderGroup(name: name.trimmingCharacters(in: .whitespaces), paths: paths)
        settings.groups.append(group)
        updateGroups()
        selectedPath = group.target(projects: snapshot?.projects ?? []).path
    }

    /// Stops the editor of the group and moves its folder to the Trash. The folders of the projects stay.
    func deleteGroup(_ target: EditorTarget) async {
        await stopEditor(for: target)
        settings.groups.removeAll { $0.target(projects: []).path == target.path }
        updateGroups()
        if selectedPath == target.path { selectedPath = Self.homeSelection }
        do {
            try FileManager.default.trashItem(at: URL(fileURLWithPath: target.path), resultingItemURL: nil)
        } catch CocoaError.fileNoSuchFile {
            // The group never started, so it has no folder.
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
