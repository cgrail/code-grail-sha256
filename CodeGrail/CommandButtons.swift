import SwiftUI
import WorkspaceCore

/// The commands that a folder uses most, as buttons. A click runs the command in the container or VM of the folder.
/// In a shell on the Mac, it only types the command (`TerminalProfile.runsCommandButtons`).
/// A command of a subfolder, like `ui: npm start`, goes to its subfolder first.
struct CommandButtons: View {
    @Environment(AppModel.self) private var model
    let target: EditorTarget

    var body: some View {
        ForEach(model.commands.top(path: target.path), id: \.self) { line in
            let command = FolderCommand(line: line)
            Button { model.typeCommand(command.line(root: target.path), for: target) } label: {
                Text(command.title).font(.callout.monospaced()).lineLimit(1)
            }
            .help((command.folder.isEmpty ? "Run “\(command.command)” in the terminal."
                   : "Run “\(command.command)” in the subfolder \(command.folder) in the terminal.")
                  + " In a shell on the Mac, the button only types it: press Return to run it.")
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
            if model.commands.top(path: target.path).isEmpty {
                Text("The commands that you run most in the terminal of this folder show here. Click one to run it in the terminal.")
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack { CommandButtons(target: target) }
                }
            }
        }
        .card()
    }
}
