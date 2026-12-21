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
    /// A running VS Code gets the file without a new load. Else, or when that fails, VS Code loads with the file.
    func quickOpen(_ item: QuickOpenItem) {
        let path = item.selection
        selectedPath = path
        guard let file = item.file else { return }
        terminals.pickedViews[path] = .editor
        guard let session = sessions[path], case .running(let url) = session.state, webViews.hasView(path: path) else {
            webViews.open(file: file, path: path)
            return
        }
        Task {
            do {
                if TartVM.isVM(session.containerName) {
                    // The VM has no `container exec`: the editor loads again with the file.
                    webViews.open(file: file, path: path)
                } else if session.containerName == LocalEditor.routeName {
                    try await EditorOpen.onMac(file, editorURL: url, storagePath: LocalEditorServer.workspaceStoragePath, runner: runner)
                } else {
                    try await EditorOpen.inContainer(file, editorURL: url, container: session.containerName, runner: runner)
                }
            } catch {
                webViews.open(file: file, path: path)
            }
        }
    }

    /// The actions that **Open Quickly** shows after `>`.
    var quickActions: [QuickAction] {
        QuickAction.available(views: WorkView.tabs(isProject: selectedTarget == nil, vm: selectedIsVM).filter(canShow),
                              hasProjects: !(snapshot?.projects.isEmpty ?? true),
                              hasPullRequests: !(newWorktreeProjectPath.flatMap { openPullRequests[$0] } ?? []).isEmpty,
                              containerTerminal: selectedTarget.map { settings.runtime($0) != .mac } ?? false,
                              macTerminal: selectedTarget != nil && macTerminal != nil)
    }

    /// Runs the action that **Open Quickly** picked. Its sheet is closed, so the action can open a sheet.
    func runPendingQuickAction() {
        guard let action = pendingQuickAction else { return }
        pendingQuickAction = nil
        switch action {
        case .showHome: selectedPath = AppModel.homeSelection
        case .show(let view): show(view)
        case .refresh: Task { await refresh() }
        case .cloneProject: showsCloneProject = true
        case .newBranch: requestNewWorktree(.newBranch)
        case .checkOutBranch: requestNewWorktree(.existingBranch)
        case .checkOutPullRequest: requestNewWorktree(.pullRequest)
        case .newContainerTerminal: openTerminal(.container)
        case .newMacTerminal: openTerminal(macTerminal)
        case .askClaude: askClaude(problem: nil)
        case .checkRequirements:
            showsPrerequisites = true
            Task { await checkPrerequisites() }
        }
    }

    /// The project of a new worktree: the selected project, else the first project.
    private var newWorktreeProjectPath: String? {
        selectedProject?.path ?? selectedTarget?.projectPath ?? snapshot?.projects.first?.path
    }

    private func requestNewWorktree(_ mode: NewWorktreeMode) {
        if let path = newWorktreeProjectPath { newWorktreeRequest = NewWorktreeRequest(projectPath: path, mode: mode) }
    }
}
