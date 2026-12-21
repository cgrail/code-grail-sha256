import Foundation
import WorkspaceCore

/// **Claude** at the bottom of the sidebar: Claude Code on the Mac in the workspace folder, as a chat or in a terminal.
/// **Ask Claude…** opens it with a question about a problem of the app.
extension AppModel {
    nonisolated static let claudeSelection = "claude"

    var showsClaude: Bool { selectedPath == Self.claudeSelection }

    /// `true` while **Claude** shows Claude Code in a tab of the workspace terminal.
    var showsClaudeTerminal: Bool { showsClaude && settings.claudeMode == .terminal }

    /// Shows **Claude**. In the terminal, it selects the tab of Claude Code, or opens one.
    func showClaude() {
        selectedPath = Self.claudeSelection
        if settings.claudeMode == .terminal { selectClaudeTab() }
    }

    func setClaudeMode(_ mode: ClaudeMode) {
        settings.claudeMode = mode
        if mode == .terminal { selectClaudeTab() }
    }

    /// Shows **Claude** with a question to Claude Code about `problem`: a new tab of the chat, or of the terminal.
    func askClaude(problem: String?, logPath: String? = nil) {
        let prompt = AskClaude.prompt(problem: problem, logPath: logPath)
        selectedPath = Self.claudeSelection
        switch settings.claudeMode {
        case .chat:
            claudeChats.add()
            sendToClaude(prompt)
        case .terminal:
            runClaude(AskClaude.command(prompt: prompt))
        }
    }

    /// Asks Claude Code `question` in the selected chat. Claude can read the workspace folder and the logs of the app.
    func sendToClaude(_ question: String) {
        let chatID = claudeChats.selectedID
        let sessionID = claudeChats.selected.sessionID
        let folder = workspaceTerminalTarget.path
        claudeChats.update(chatID) { $0.start(question) }
        Task {
            let result: Result<(text: String, sessionID: String?), Error>
            do {
                result = .success(try await ClaudeChat.ask(question, in: folder, sessionID: sessionID,
                                                           readableFolder: LogFile.folder.path, runner: runner))
            } catch {
                result = .failure(error)
            }
            // The answer goes to the tab of the question, also when another tab is selected now.
            claudeChats.update(chatID) { $0.finish(result) }
        }
    }

    /// Selects the tab of Claude Code in the workspace terminal, or opens one.
    private func selectClaudeTab() {
        let path = workspaceTerminalTarget.path
        if let tab = terminals.tabs[path]?.tabs.first(where: { $0.panes.contains { $0.profile == Self.claudeProfile } }) {
            terminals.tabs[path]?.selectedID = tab.id
        } else {
            runClaude("claude")
        }
    }

    private static let claudeProfile = TerminalProfile.mac(shell: "Claude")

    private func runClaude(_ command: String) {
        terminals.run(command, in: macTerminal?.id ?? "/bin/zsh", as: Self.claudeProfile, for: workspaceTerminalTarget)
    }
}
