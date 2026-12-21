import SwiftUI
import WorkspaceCore

/// The terminal view of a folder without an open tab: the shells that it can open, and the commands that ran most.
struct EmptyTerminalView: View {
    @Environment(\.theme) private var theme
    @Environment(AppModel.self) private var model
    let target: EditorTarget

    var body: some View {
        let runtime = model.runtime(target)
        // The shortcuts work only for a folder of a project, not in the terminal of the workspace.
        let hasShortcuts = model.selectedTarget?.path == target.path
        VStack(spacing: 24) {
            PageIcon(systemImage: "terminal")
            VStack(spacing: 8) {
                Text("No Terminal").font(.largeTitle.weight(.bold))
                FolderLine(path: target.path)
            }
            HStack(spacing: 12) {
                if runtime != .mac {
                    card(.sandbox(runtime, macShells: model.terminals.macShells),
                         title: runtime == .vm ? "New VM Terminal" : "New Container Terminal", shortcut: hasShortcuts ? "⌘T" : nil)
                }
                if let mac = model.macTerminal {
                    card(mac, title: "New Mac Terminal", shortcut: hasShortcuts ? "⇧⌘T" : nil)
                }
            }
            if !model.commands.top(path: target.path).isEmpty { CommandsCard(target: target).fixedSize(horizontal: false, vertical: true) }
        }
        .frame(maxWidth: 640)
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(theme.page)
    }

    private func card(_ profile: TerminalProfile, title: String, shortcut: String?) -> some View {
        ActionCardButton(systemImage: profile.symbol, title: title, detail: profile.title, badge: shortcut) {
            model.terminals.open(profile, for: target)
        }
    }
}
