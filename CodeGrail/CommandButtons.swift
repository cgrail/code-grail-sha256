import SwiftUI
import WorkspaceCore

/// The commands that a folder uses most, as buttons. A click runs the command in the container or VM of the folder.
/// In a shell on the Mac, it only types the command (`TerminalProfile.runsCommandButtons`).
/// A command of a subfolder, like `ui: npm start`, goes to its subfolder first. Each button shows how often the command ran
/// and its shortcut: ⌥⌘1 to ⌥⌘5 run the buttons by their place.
struct CommandButtons: View {
    @Environment(AppModel.self) private var model
    let target: EditorTarget

    var body: some View {
        let lines = model.commands.top(path: target.path)
        // The shortcuts run the commands of the selected folder, so they do not work in the terminal of the workspace.
        let hasShortcuts = model.selectedTarget?.path == target.path
        ForEach(Array(lines.enumerated()), id: \.element) { index, line in
            let command = FolderCommand(line: line)
            let count = model.commands.count(of: line, path: target.path)
            Button { model.typeCommand(command.line(root: target.path), for: target) } label: {
                HStack(spacing: 6) {
                    Text(command.title).font(.callout.monospaced()).lineLimit(1)
                    Text("×\(count)").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                    if hasShortcuts { Text("⌥⌘\(index + 1)").font(.callout).foregroundStyle(.secondary) }
                }
            }
            .help((command.folder.isEmpty ? "Run “\(command.command)” in the terminal."
                   : "Run “\(command.command)” in the subfolder \(command.folder) in the terminal.")
                  + " It ran \(count) \(count == 1 ? "time" : "times"). In a shell on the Mac, the button only types it: press Return to run it.")
        }
    }
}

/// The commands of a folder in **Overview**.
struct CommandsCard: View {
    @Environment(AppModel.self) private var model
    let target: EditorTarget

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            CardHeader("Commands", systemImage: "apple.terminal") { EmptyView() }
            if !model.hasCommands(path: target.path) {
                Text("The commands of the project, like the scripts of package.json, and the commands that you run most in the terminal of this folder show here. Click one, or press ⌥⌘1 to ⌥⌘5, to run it in the terminal.")
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                CommandRow(target: target, wraps: true)
            }
        }
        .card()
        .readsProjectActions(of: target, model: model)
    }
}
