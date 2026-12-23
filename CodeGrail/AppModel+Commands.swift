import Foundation
import WorkspaceCore

/// The commands that each folder uses most. The shells of the app report each command that succeeds.
extension AppModel {
    func recordCommand(_ command: String, path: String) {
        commands.record(command, path: path)
        try? commands.save()
    }

    /// The command buttons of the selected folder, the most used first. ⌥⌘1 to ⌥⌘5 run them.
    var selectedCommands: [FolderCommand] {
        selectedTarget.map { commands.top(path: $0.path).map(FolderCommand.init(line:)) } ?? []
    }

    /// Runs `command` of the selected folder, like a click on its button.
    func runSelectedCommand(_ command: FolderCommand) {
        guard let target = selectedTarget else { return }
        typeCommand(command.line(root: target.path), for: target)
    }

    /// Shows the terminal of `target` and types `command` without Return, so the user checks it and presses Return.
    func typeCommand(_ command: String, for target: EditorTarget) {
        terminals.pickedViews[target.path] = .terminal
        terminals.type(command, for: target, default: defaultTerminal)
    }

    /// Reads the commands of the project files, like `package.json`, away from the main thread.
    func loadProjectActions(of target: EditorTarget) async {
        // The workspace folder has all projects as subfolders.
        guard target.path != workspaceTerminalTarget.path else { return }
        let runtime = runtime(target)
        let groups = await Task.detached {
            ProjectActions.groups(in: target.path, macOS: runtime != .container, followsLinks: target.kind == .group,
                                  missingTools: runtime == .mac ? ProjectActions.toolsMissingOnMac() : [])
        }.value
        if projectActions[target.path] != groups { projectActions[target.path] = groups }
    }

    func projectActionLayout(for target: EditorTarget) -> (buttons: [FolderCommand], menu: [ProjectActionGroup]) {
        ProjectActions.layout(projectActions[target.path] ?? [], used: commands.top(path: target.path))
    }

    /// `true` when the folder has a command that ran, or project files with commands.
    func hasCommands(path: String) -> Bool {
        !commands.top(path: path).isEmpty || !(projectActions[path] ?? []).isEmpty
    }
}
