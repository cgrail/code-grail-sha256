import AppKit
import WorkspaceCore

/// Groups: folders of different projects in one container, one VS Code window and one terminal.
extension AppModel {
    /// Saves a new or changed group with the folders in `paths` and selects it.
    /// A running editor starts again when the folders change, because the links and the mounts change.
    func saveGroup(_ group: FolderGroup, name: String, paths: [String]) {
        let old = settings.groups.firstIndex { $0.id == group.id }
        let saved = old == nil ? FolderGroup(name: name.trimmingCharacters(in: .whitespaces), paths: paths)
                               : group.edited(name: name, paths: paths)
        if let old { settings.groups[old] = saved } else { settings.groups.append(saved) }
        updateSnapshot()
        let target = saved.target(projects: snapshot?.projects ?? [])
        if old != nil, paths != group.paths, sessions[target.path] != nil { restartEditor(for: target) }
        editedGroup = nil
        selectedPath = target.path
    }

    /// Shows **Edit Group** for the group of `target`.
    func editGroup(_ target: EditorTarget) {
        editedGroup = settings.groups.first { $0.target(projects: []).path == target.path }
    }

    /// Stops the editor of the group and moves its folder to the Trash. The folders of the projects stay.
    func deleteGroup(_ target: EditorTarget) async {
        await stopEditor(for: target)
        settings.groups.removeAll { $0.target(projects: []).path == target.path }
        updateSnapshot()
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
