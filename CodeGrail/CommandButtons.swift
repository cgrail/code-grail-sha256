import SwiftUI
import WorkspaceCore

/// The commands that a folder uses most, as buttons. A click runs the command in the container or VM of the folder.
/// In a shell on the Mac, it only types the command (`TerminalProfile.runsCommandButtons`).
struct CommandButtons: View {
    @Environment(AppModel.self) private var model
    let target: EditorTarget

    var body: some View {
        ForEach(model.commands.top(path: target.path), id: \.self) { command in
            Button { model.typeCommand(command, for: target) } label: {
                Text(command).font(.callout.monospaced()).lineLimit(1)
            }
            .help("Run “\(command)” in the terminal. In a shell on the Mac, the button only types it: press Return to run it.")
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
