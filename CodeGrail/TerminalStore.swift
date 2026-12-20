import Foundation
import Observation
import WorkspaceCore

/// One tab of the terminal view: a shell in the container or on the Mac.
struct TerminalTab: Identifiable {
    let id = UUID().uuidString
    let place: TerminalPlace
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
    /// The terminal tabs of each target, by path. No entry: the terminal view opens a container tab.
    private(set) var tabs: [String: [TerminalTab]] = [:]
    /// The tab that the terminal view shows, by path.
    var selectedTabs: [String: String] = [:]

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

    /// Opens a new tab with a shell in the folder of `target` and shows it.
    func open(_ place: TerminalPlace, for target: EditorTarget) {
        let command = switch place {
        case .container: TerminalCommand.containerShell(for: target)
        case .mac: TerminalCommand.macShell(Self.loginShell)
        }
        let tab = TerminalTab(place: place, view: TerminalSurfaceView(command: command, workingDirectory: target.path))
        let id = tab.id
        tab.view.onClose = { [weak self] in self?.close(tabID: id, path: target.path) }
        tabs[target.path, default: []].append(tab)
        selectedTabs[target.path] = tab.id
    }

    /// Ends the shell of a tab and removes the tab.
    func close(tabID: String, path: String) {
        guard let list = tabs[path] else { return }
        selectedTabs[path] = ListSelection.afterRemoving(tabID, from: list.map(\.id), selected: selectedTabs[path])
        list.first { $0.id == tabID }?.view.close()
        tabs[path] = list.filter { $0.id != tabID }
    }

    /// Ends the terminals of `path`, for example because its container stops.
    func remove(path: String) {
        tabs[path]?.forEach { $0.view.close() }
        tabs[path] = nil
        selectedTabs[path] = nil
    }

    /// The login shell of the user, like Terminal uses it.
    private static let loginShell = getpwuid(getuid()).flatMap { String(validatingCString: $0.pointee.pw_shell) } ?? "/bin/zsh"
}
