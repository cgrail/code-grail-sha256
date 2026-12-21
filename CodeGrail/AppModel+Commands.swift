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
}
