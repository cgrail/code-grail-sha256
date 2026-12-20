import Foundation
import Observation
import WorkspaceCore

/// One shell of the terminal view, in the container or on the Mac.
struct TerminalPane: Identifiable {
    let id = UUID().uuidString
    let profile: TerminalProfile
    let view: TerminalSurfaceView
}

/// The terminals of the projects and worktrees, and which view each one shows.
/// A terminal stays alive when the user switches to another target or to the editor.
@MainActor
@Observable
final class TerminalStore {
    /// The view that the user picked for a target, by path. Other targets show the default view.
    var pickedViews: [String: WorkView] = [:]
    /// The view that the back button of the network log returns to, by path.
    private var viewsBeforeNetwork: [String: WorkView] = [:]
    /// The terminal tabs of each target, by path. No entry: the terminal view opens a tab with the default profile.
    var tabs: [String: TerminalTabs<TerminalPane>] = [:]
    /// The shells on the Mac, fish first.
    let macShells = MacShells.available(loginShell: loginShell)

    func shownView(for path: String, default defaultView: WorkView?) -> WorkView {
        pickedViews[path] ?? defaultView ?? .editor
    }

    /// Consumed once by Git when a row in Overview opens it.
    var gitSelection: [String: (commit: String, file: String?)] = [:]

    func showGit(path: String, commit: String?, file: String? = nil) {
        gitSelection[path] = commit.map { ($0, file) }
        pickedViews[path] = .history
    }

    func showNetwork(path: String, default defaultView: WorkView?) {
        let current = shownView(for: path, default: defaultView)
        if current != .network { viewsBeforeNetwork[path] = current }
        pickedViews[path] = .network
    }

    func leaveNetwork(path: String) {
        pickedViews[path] = viewsBeforeNetwork.removeValue(forKey: path)
    }

    /// Opens a new tab with a shell of `profile` in the folder of `target` and shows it.
    func open(_ profile: TerminalProfile, for target: EditorTarget) {
        tabs[target.path, default: TerminalTabs()].add(pane(profile, for: target))
    }

    /// Opens a shell next to the shells of the selected tab, of the same kind as the last one.
    /// Without a tab, a shell of `defaultProfile`.
    func split(for target: EditorTarget, default defaultProfile: TerminalProfile) {
        let current = tabs[target.path]
        let profile = current?.tabs.first { $0.id == current?.selectedID }?.panes.last?.profile ?? defaultProfile
        split(profile, for: target)
    }

    /// Opens a shell of `profile` next to the shells of the selected tab.
    func split(_ profile: TerminalProfile, for target: EditorTarget) {
        tabs[target.path, default: TerminalTabs()].split(adding: pane(profile, for: target))
    }

    /// Ends the shells of a tab and removes the tab.
    func close(tabID: String, path: String) {
        tabs[path]?.removeTab(tabID).forEach { $0.view.close() }
        focusSelectedTab(path: path)
    }

    /// Ends one shell of a split tab. The tab closes with its last shell.
    func close(paneID: String, path: String) {
        tabs[path]?.removePanes { $0.id == paneID }.forEach { $0.view.close() }
        focusSelectedTab(path: path)
    }

    /// Gives the keyboard to the last shell of the selected tab, so that the next ⌘W closes it.
    private func focusSelectedTab(path: String) {
        guard let tabs = tabs[path], let view = tabs.tabs.first(where: { $0.id == tabs.selectedID })?.panes.last?.view else { return }
        DispatchQueue.main.async { view.window?.makeFirstResponder(view) }
    }

    /// Ends the container shells of `path`, because its container stops. The shells on the Mac stay open.
    func closeContainerTerminals(path: String) {
        tabs[path]?.removePanes { $0.profile.isContainer }.forEach { $0.view.close() }
        if tabs[path]?.tabs.isEmpty == true { tabs[path] = nil }
    }

    private func pane(_ profile: TerminalProfile, for target: EditorTarget) -> TerminalPane {
        let pane = TerminalPane(profile: profile,
                                view: TerminalSurfaceView(command: TerminalCommand.shell(profile, for: target),
                                                          workingDirectory: target.path))
        let id = pane.id
        pane.view.onClose = { [weak self] in
            _ = self?.tabs[target.path]?.removePanes { $0.id == id }
        }
        pane.view.onCloseRequest = { [weak self] in self?.close(paneID: id, path: target.path) }
        return pane
    }
}

/// The login shell of the user, like Terminal uses it.
private let loginShell = getpwuid(getuid()).flatMap { String(validatingCString: $0.pointee.pw_shell) } ?? "/bin/zsh"

extension AppModel {
    /// The shell that a new terminal tab runs, from the settings.
    var defaultTerminal: TerminalProfile {
        TerminalProfile.saved(settings.defaultTerminal, macShells: terminals.macShells)
    }

    /// The shell on the Mac for **New Mac Terminal** and the laptop button.
    var macTerminal: TerminalProfile? {
        TerminalProfile.mac(default: settings.defaultTerminal, macShells: terminals.macShells)
    }

    /// The commands in the File menu: show the terminal of the selected target and open a shell of `profile`.
    /// Without a profile, split the selected tab.
    func openTerminal(_ profile: TerminalProfile?) {
        guard let target = selectedTarget else { return }
        terminals.pickedViews[target.path] = .terminal
        if let profile {
            terminals.open(profile, for: target)
        } else {
            terminals.split(for: target, default: defaultTerminal)
        }
    }
}
