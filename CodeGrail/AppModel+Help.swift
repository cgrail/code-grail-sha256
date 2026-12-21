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
}
