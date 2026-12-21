import AppKit
import WorkspaceCore

/// Claude Code in VS Code of a container or VM waits for the user, or is done with a task.
/// Folders on the Mac have no marker: the app does not change the Claude settings of the user.
extension AppModel {
    /// Reads the marker of each running container and VM. A folder whose VS Code the user looks at gets no bell.
    func checkEditorAttention() async {
        for (path, session) in sessions {
            guard case .running = session.state, session.containerName != LocalEditor.routeName else { continue }
            let name = session.containerName
            let asks = TartVM.isVM(name) ? await EditorAttention.check(vm: name, runner: runner)
                                         : await EditorAttention.check(container: name, runner: runner)
            if asks && !looksAtEditor(path) { editorAttention.insert(path) }
        }
    }

    /// Removes the bell of the selected folder when its VS Code shows.
    func seeEditor() {
        if let selectedPath, looksAtEditor(selectedPath) { editorAttention.remove(selectedPath) }
    }

    private func looksAtEditor(_ path: String) -> Bool {
        NSApp.isActive && selectedPath == path && shownView == .editor && !showsSubView
    }
}
