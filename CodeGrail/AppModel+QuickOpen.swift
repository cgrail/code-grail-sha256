import Foundation
import WorkspaceCore

/// **Open Quickly** (⌘G): find a project, a folder or a file of all projects.
extension AppModel {
    /// The files of all folders of all projects. Git reads the folders at the same time.
    func quickOpenFiles() async -> [QuickOpenItem] {
        let targets = (snapshot?.projects ?? []).flatMap { [$0.mainCheckout] + $0.worktrees }
        let runner = self.runner
        return await withTaskGroup(of: [QuickOpenItem].self) { group in
            for target in targets { group.addTask { await QuickOpen.files(of: target, runner: runner) } }
            return await group.reduce(into: []) { $0 += $1 }
        }
    }

    /// Selects the project or folder of `item`. A file opens in VS Code of its folder.
    func quickOpen(_ item: QuickOpenItem) {
        selectedPath = item.selection
        guard let file = item.file else { return }
        terminals.pickedViews[item.selection] = .editor
        webViews.open(file: file, path: item.selection)
    }
}
