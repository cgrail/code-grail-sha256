import SwiftUI
import WorkspaceCore

/// The commands of the project files of a folder, like the scripts of `package.json`, next to the commands that ran most.
/// A click works like a click on a `CommandButtons` button.
struct ProjectActionButtons: View {
    @Environment(AppModel.self) private var model
    let target: EditorTarget

    var body: some View {
        ForEach(model.projectActionLayout(for: target).buttons, id: \.line) { command in
            Button { model.typeCommand(command.line(root: target.path), for: target) } label: {
                Text(command.title).font(.callout.monospaced()).lineLimit(1)
            }
            .help("Run “\(command.title)” in the terminal. In a shell on the Mac, the button only types it: press Return to run it.")
        }
    }
}

/// All commands of the project files, when they are too many for buttons. The main commands of each tool are on top,
/// and the others are in a submenu.
struct ProjectActionMenu: View {
    @Environment(AppModel.self) private var model
    let target: EditorTarget

    var body: some View {
        let groups = model.projectActionLayout(for: target).menu
        if !groups.isEmpty {
            Menu("More") {
                ForEach(groups) { group in
                    Section(group.title) {
                        items(group.main)
                        if !group.others.isEmpty { Menu("Other Commands") { items(group.others) } }
                    }
                }
            }
            .fixedSize()
            .help("Show all commands of the project files, like package.json")
        }
    }

    private func items(_ commands: [FolderCommand]) -> some View {
        ForEach(commands, id: \.line) { command in
            Button(command.title) { model.typeCommand(command.line(root: target.path), for: target) }
        }
    }
}

/// One row with the commands that ran most, the commands of the project files and their menu.
struct CommandRow: View {
    let target: EditorTarget

    var body: some View {
        HStack {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack {
                    CommandButtons(target: target)
                    ProjectActionButtons(target: target)
                }
            }
            // Outside of the scroll view, so that the menu always shows.
            ProjectActionMenu(target: target)
        }
    }
}

extension View {
    /// Reads the project files of `target` while the view shows, also after a change by the container.
    func readsProjectActions(of target: EditorTarget, model: AppModel, isShown: Bool = true) -> some View {
        task(id: "\(isShown) \(target.path)") {
            while isShown, !Task.isCancelled {
                await model.loadProjectActions(of: target)
                try? await Task.sleep(for: .seconds(10))
            }
        }
    }
}
