import Foundation
import WorkspaceCore

/// The terminal of the whole workspace: shells on the Mac in the workspace folder, opened at the bottom of the sidebar.
/// Installs, and **Claude** in the terminal, run in its tabs too.
extension AppModel {
    nonisolated static let workspaceTerminalSelection = "workspace-terminal"

    var showsWorkspaceTerminal: Bool { selectedPath == Self.workspaceTerminalSelection }

    /// The folder of the workspace terminal: the workspace folder, else the home folder.
    var workspaceTerminalTarget: EditorTarget {
        let path = workspaceRootPath ?? FileManager.default.homeDirectoryForCurrentUser.path
        return EditorTarget(path: path, name: "Workspace", branch: nil, kind: .mainCheckout, projectPath: path)
    }

    /// The target of the terminal tabs in `path`: a folder of a project, or the workspace.
    func terminalTarget(path: String) -> EditorTarget? {
        snapshot?.target(withPath: path) ?? (path == workspaceTerminalTarget.path ? workspaceTerminalTarget : nil)
    }

    /// Where the shells of a target run. The workspace terminal runs on the Mac.
    func runtime(_ target: EditorTarget) -> FolderRuntime {
        target.path == workspaceTerminalTarget.path && snapshot?.target(withPath: target.path) == nil ? .mac : settings.runtime(target)
    }

    /// Shows the workspace terminal and runs `command` in a new tab. The name of the tab is `name · Mac`.
    func runInWorkspaceTerminal(_ command: String, name: String) {
        selectedPath = Self.workspaceTerminalSelection
        terminals.run(command, in: macTerminal?.id ?? "/bin/zsh", as: .mac(shell: name), for: workspaceTerminalTarget)
    }
}
