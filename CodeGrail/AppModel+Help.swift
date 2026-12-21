import Foundation
import WorkspaceCore

/// Help for the user: the check of the tools on the Mac, and questions to Claude Code.
extension AppModel {
    /// Opens a tab of the workspace terminal with Claude Code on the Mac that looks at `problem`.
    func askClaude(problem: String?, logPath: String? = nil) {
        runInWorkspaceTerminal(AskClaude.command(prompt: AskClaude.prompt(problem: problem, logPath: logPath)), name: "Claude")
    }

    /// Checks the tools on the Mac. The first check shows all missing items. Later checks show
    /// the window only when a required item is missing.
    func checkPrerequisites(showsWhenMissing: Bool = false) async {
        prerequisites = await PrerequisiteCheck(runner: runner).run()
        guard showsWhenMissing else { return }
        let isFirstCheck = !UserDefaults.standard.bool(forKey: "checkedPrerequisites")
        UserDefaults.standard.set(true, forKey: "checkedPrerequisites")
        if prerequisites.contains(where: { !$0.isMet && ($0.isRequired || isFirstCheck) }) {
            showsPrerequisites = true
        }
    }

    /// `true` when the last check found no Tart, or a VM did not start without it.
    var tartMissing: Bool {
        prerequisites.contains { $0.item == .tart && !$0.isMet } || sessions.values.contains { $0.state == .missingTart }
    }

    /// `true` when the last check found no container tool, or a container did not start without it.
    var containerToolMissing: Bool {
        prerequisites.contains { $0.item == .containerTool && !$0.isMet } || sessions.values.contains { $0.state == .missingContainerTool }
    }

    /// `true` when a VM of the project could not start, because the firewall of the Mac blocks the app.
    func macFirewallBlocks(projectPath: String) -> Bool {
        sessions.contains { path, session in
            session.state == .macFirewallBlocks && snapshot?.target(withPath: path)?.projectPath == projectPath
        }
    }

    /// **Try Again** after a change of the firewall of the Mac: starts the VMs that it blocked.
    func retryMacFirewall() {
        for (path, session) in sessions where session.state == .macFirewallBlocks {
            if let target = snapshot?.target(withPath: path) { restartEditor(for: target) }
        }
    }

    /// **Check Again** after an install of Tart or the container tool: checks the Mac again,
    /// and starts the VMs and containers that could not start without it.
    func checkToolsAgain() async {
        await checkPrerequisites()
        for (path, session) in sessions where session.state == .missingTart || session.state == .missingContainerTool {
            if let target = snapshot?.target(withPath: path) { restartEditor(for: target) }
        }
    }
}
