import Foundation
import Observation
import WorkspaceCore

/// One shell of the terminal view, in the container, in the VM or on the Mac.
struct TerminalPane: Identifiable {
    let id = UUID().uuidString
    let profile: TerminalProfile
    let view: TerminalSurfaceView
    /// `true` for a pane that runs one command, like Claude Code. A split next to it opens a shell.
    var runsCommand = false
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
    /// Where the target runs. A container shell opens in the VM or on the Mac when the target runs there.
    var runtime: (EditorTarget) -> FolderRuntime = { _ in .container }
    /// The views that the settings hide.
    var hiddenViews: () -> [WorkView] = { [] }
    /// The panes whose program asked for attention, like a question of Claude Code, by pane ID.
    var attention: Set<String> = []
    /// A shell of a target reported a command that succeeded: the command and the path of the target.
    var commandRan: (String, String) -> Void = { _, _ in }
    /// The user clicked a link in a shell of a target: the link, the path of the target, and `true` in a container.
    var linkClicked: (String, String, Bool) -> Void = { _, _, _ in }

    init() {
        // Also after an update of the app, so that the shells get the new start files.
        try? TerminalCommand.writeShellFiles()
    }

    /// `true` when a pane of `tab` asks for attention.
    func asksForAttention(_ tab: TerminalTabs<TerminalPane>.Tab) -> Bool {
        tab.panes.contains { attention.contains($0.id) }
    }

    /// `true` when a pane of the target in `path` asks for attention.
    func asksForAttention(path: String) -> Bool {
        tabs[path]?.tabs.contains(where: asksForAttention) ?? false
    }

    func shownView(for path: String, default defaultView: WorkView?) -> WorkView {
        WorkView.shown(picked: pickedViews[path], default: defaultView, isProject: false, hidden: hiddenViews())
    }

    /// Consumed once by Git when a row in Overview opens it.
    var gitSelection: [String: (commit: String, file: String?)] = [:]

    func showGit(path: String, commit: String?, file: String? = nil) {
        gitSelection[path] = commit.map { ($0, file) }
        pickedViews[path] = .history
    }

    /// Shows **Git** of the main folder in place of the page of the project in `path`. It starts no container.
    func showProjectGit(path: String, commit: String?) {
        gitSelection[path] = commit.map { ($0, nil) }
        pickedViews[WorkspaceSnapshot.selection(ofProject: path)] = .history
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

    /// Types `command` into the shell with the keyboard in the selected tab of `target`, or else into a new tab of `profile`.
    /// A container or VM shell runs it with Return, a shell on the Mac does not. A pane that runs one command,
    /// like Claude Code, gets no text.
    func type(_ command: String, for target: EditorTarget, default profile: TerminalProfile) {
        let selected = tabs[target.path]?.selectedTab
        let focused = selected?.panes.first { $0.view.window?.firstResponder === $0.view } ?? selected?.panes.last
        if let focused, !focused.runsCommand {
            focused.view.type(command)
            if focused.profile.runsCommandButtons { focused.view.pressReturn() }
            DispatchQueue.main.async { focused.view.window?.makeFirstResponder(focused.view) }
        } else {
            let runs = profile.on(runtime(target), macShells: macShells).runsCommandButtons
            tabs[target.path, default: TerminalTabs()].add(pane(profile, for: target, input: command + (runs ? "\n" : "")))
        }
    }

    /// Opens a new tab with `shell` on the Mac in the folder of `target`, types `command` into it and shows it.
    /// The shell stays when the command ends, and the command is in its history. `profile` names the tab.
    func run(_ command: String, in shell: String, as profile: TerminalProfile, for target: EditorTarget) {
        tabs[target.path, default: TerminalTabs()].add(pane(profile, for: target, command: (command, shell)))
    }

    /// Opens a shell in the selected tab next to the shell with the keyboard: to the right, or with `down` below it.
    /// Without `profile`, a shell of the same kind as the shell with the keyboard, else of `defaultProfile`.
    func split(_ profile: TerminalProfile? = nil, down: Bool, for target: EditorTarget, default defaultProfile: TerminalProfile) {
        let isFocused: (TerminalPane) -> Bool = { $0.view.window?.firstResponder === $0.view }
        let selected = tabs[target.path]?.selectedTab
        let next = (selected?.panes.first(where: isFocused) ?? selected?.panes.last).flatMap { $0.runsCommand ? nil : $0.profile }
        let kind = profile ?? next ?? defaultProfile
        tabs[target.path, default: TerminalTabs()].split(adding: pane(kind, for: target), down: down, nextTo: isFocused)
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

    /// Ends the container and VM shells of `path`, because its container or VM stops. The shells on the Mac stay open.
    func closeContainerTerminals(path: String) {
        tabs[path]?.removePanes { $0.profile.isSandbox }.forEach { $0.view.close() }
        if tabs[path]?.tabs.isEmpty == true { tabs[path] = nil }
    }

    /// `input` is text that the shell gets after the start, like typed keys.
    private func pane(_ profile: TerminalProfile, for target: EditorTarget, command: (line: String, shell: String)? = nil,
                      input: String? = nil) -> TerminalPane {
        let profile = command == nil ? profile.on(runtime(target), macShells: macShells) : profile
        let pane = TerminalPane(profile: profile,
                                view: command.map { TerminalSurfaceView(typing: $0.line, in: $0.shell, folder: target.path) }
                                    ?? TerminalSurfaceView(command: TerminalCommand.shell(profile, for: target), workingDirectory: target.path,
                                                           input: input),
                                runsCommand: command != nil)
        pane.view.focusWhenAttached = true
        let id = pane.id
        pane.view.onCommand = { [weak self] in self?.commandRan($0, target.path) }
        pane.view.onOpenURL = { [weak self] in self?.linkClicked($0, target.path, profile == .container) }
        pane.view.onAttention = { [weak self] asks in
            if asks { self?.attention.insert(id) } else { self?.attention.remove(id) }
        }
        pane.view.onClose = { [weak self] in
            _ = self?.tabs[target.path]?.removePanes { $0.id == id }
        }
        pane.view.onCloseRequest = { [weak self] in self?.close(paneID: id, path: target.path) }
        return pane
    }
}

/// The login shell of the user, like Terminal uses it.
private let loginShell = getpwuid(getuid()).flatMap { String(validatingCString: $0.pointee.pw_shell) } ?? "/bin/zsh"

extension TerminalSurfaceView {
    /// `shell` on the Mac in `folder`, with `command` typed into it. The shell stays when the command ends.
    convenience init(typing command: String, in shell: String, folder: String? = nil) {
        self.init(command: TerminalCommand.macShell(shell), workingDirectory: folder, input: command + "\n")
    }
}

extension AppModel {
    /// The shell that a new terminal tab runs, from the settings.
    var defaultTerminal: TerminalProfile {
        TerminalProfile.saved(settings.defaultTerminal, macShells: terminals.macShells)
    }

    /// The shell on the Mac for **New Mac Terminal**, the laptop button and the commands, like installs.
    var macTerminal: TerminalProfile? {
        TerminalProfile.mac(default: settings.defaultTerminal, macShells: terminals.macShells)
    }

    /// The commands in the File menu: show the terminal of the selected target and open a shell of `profile`.
    func openTerminal(_ profile: TerminalProfile?) {
        guard let target = selectedTarget, let profile else { return }
        terminals.pickedViews[target.path] = .terminal
        terminals.open(profile, for: target)
    }

    /// **Split Right** and **Split Down** in the File menu.
    func splitTerminal(down: Bool) {
        guard let target = selectedTarget else { return }
        terminals.pickedViews[target.path] = .terminal
        terminals.split(down: down, for: target, default: defaultTerminal)
    }
}
