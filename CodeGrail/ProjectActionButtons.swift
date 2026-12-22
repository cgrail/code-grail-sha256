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

/// The commands that ran most, the commands of the project files and their menu.
struct CommandRow: View {
    let target: EditorTarget
    /// `true` starts a new row when the buttons are too wide. `false` keeps one row that scrolls.
    var wraps = false

    var body: some View {
        HStack(alignment: wraps ? .top : .center) {
            if wraps {
                WrappingRow { buttons }
            } else {
                ScrollView(.horizontal, showsIndicators: false) { HStack { buttons } }
            }
            // Outside of the scroll view, so that the menu always shows.
            ProjectActionMenu(target: target)
        }
    }

    @ViewBuilder private var buttons: some View {
        CommandButtons(target: target)
        ProjectActionButtons(target: target)
    }
}

/// Puts its views in a row and starts a new row when the next view does not fit.
private struct WrappingRow: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let frames = frames(subviews, width: proposal.width ?? .infinity)
        let used = frames.map(\.maxX).max() ?? 0
        // The full width keeps the menu at the right.
        let width = proposal.width.flatMap { $0.isFinite ? $0 : nil } ?? used
        return CGSize(width: width, height: frames.map(\.maxY).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (subview, frame) in zip(subviews, frames(subviews, width: bounds.width)) {
            subview.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY), proposal: ProposedViewSize(frame.size))
        }
    }

    private func frames(_ subviews: Subviews, width: CGFloat) -> [CGRect] {
        let sizes = subviews.map { subview in
            let size = subview.sizeThatFits(.unspecified)
            // A command that is wider than the card gets a shorter title with "…".
            return size.width > width ? subview.sizeThatFits(ProposedViewSize(width: width, height: nil)) : size
        }
        return WrappingRows.frames(sizes: sizes, width: width, spacing: 8)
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
