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
    /// A running VS Code in a container gets the file without a new load. Else VS Code loads with the file.
    func quickOpen(_ item: QuickOpenItem) {
        let path = item.selection
        selectedPath = path
        guard let file = item.file else { return }
        terminals.pickedViews[path] = .editor
        guard let session = sessions[path], case .running(let url) = session.state,
              session.containerName != LocalEditor.routeName, webViews.hasView(path: path) else {
            webViews.open(file: file, path: path)
            return
        }
        Task {
            do {
                try await QuickOpen.openInContainer(file, editorURL: url, container: session.containerName, runner: runner)
            } catch {
                webViews.open(file: file, path: path)
            }
        }
    }
}
