import AppKit
import WorkspaceCore

/// Worktrees and projects: create, check out and remove them.
extension AppModel {
    /// The project whose page the sidebar selection shows. Its page starts no container.
    var selectedProject: Project? {
        selectedPath.flatMap { snapshot?.project(forSelection: $0) }
    }

    /// The view of the selected target, or **Overview** or **Git** of the selected project. `nil` on **Home**.
    var shownView: WorkView? {
        if let target = selectedTarget { return terminals.shownView(for: target.path, default: defaultView(for: target.path)) }
        guard let selectedPath, selectedProject != nil else { return nil }
        return WorkView.shown(picked: terminals.pickedViews[selectedPath], default: nil, isProject: true)
    }

    /// The view of the folder in `path` when the user picked none. A folder that does not run shows **Overview**,
    /// also while it starts or after a failed start: **Overview** shows the progress and the error.
    /// It stays on **Overview** when the start ends, until the user selects another folder.
    func defaultView(for path: String) -> WorkView? {
        let runs = if case .running = sessions[path]?.state { true } else { false }
        return WorkView.defaultView(setting: settings.defaultView, runs: runs, staysOnOverview: heldOverviewPath == path)
    }

    /// `true` when the selected folder runs in a VM, so it has the **VM** tab.
    var selectedIsVM: Bool {
        selectedTarget.map { settings.runtime($0) == .vm } ?? false
    }

    /// The views at the top of the window for the selection, without the views that the settings hide.
    var tabs: [WorkView] {
        WorkView.tabs(isProject: selectedTarget == nil, vm: selectedIsVM, group: selectedTarget?.kind == .group,
                      hidden: settings.hiddenViews, order: settings.orderedViews)
    }

    /// `true` when the selection has `view` at the top of the window.
    func canShow(_ view: WorkView) -> Bool {
        (selectedTarget != nil || selectedProject != nil) && tabs.contains(view)
    }

    /// Shows `view` of the selected worktree or project, like a click at the top of the window.
    func show(_ view: WorkView) {
        guard canShow(view), let selectedPath else { return }
        terminals.pickedViews[selectedPath] = view
    }

    /// Moves a project in the sidebar. See `AppSettings.moveProject`.
    func moveProject(rows: [String?], from source: Int, to destination: Int) {
        settings.moveProject(rows: rows, from: source, to: destination, projects: snapshot?.projects ?? [])
        updateSnapshot()
    }

    /// `runtime` is where the new worktree runs. `nil` uses the runtime of the project.
    func createWorktree(project: Project, branch: String, createBranch: Bool, baseRef: String?, runtime: FolderRuntime? = nil) async throws {
        guard let snapshot else { return }
        let plan = try WorktreePlanner.plan(project: project, rootPath: snapshot.rootPath, branch: branch,
                                            createBranch: createBranch, baseRef: baseRef,
                                            folderExists: { FileManager.default.fileExists(atPath: $0) })
        try FileManager.default.createDirectory(atPath: snapshot.worktreesPath, withIntermediateDirectories: true)
        try await runner.runChecked("git", plan.gitArguments)
        await refresh()
        // Before the selection, which starts the editor of the worktree.
        if let target = self.snapshot?.target(withPath: plan.path) {
            settings.setRuntime(runtime ?? settings.runtime(projectPath: project.path), for: target)
        }
        selectedPath = plan.path
    }

    /// Fetches pull request `number` into the branch `pr-<number>` and opens it in a new worktree.
    func createPullRequestWorktree(project: Project, number: Int, runtime: FolderRuntime? = nil) async throws {
        try await gitSync.fetchPullRequest(number, projectPath: project.path)
        try await createWorktree(project: project, branch: GitSync.pullRequestBranch(number),
                                 createBranch: false, baseRef: nil, runtime: runtime)
    }

    /// The local and remote branches of `project`. Empty when git fails.
    func branches(of project: Project) async -> [String] {
        (try? await gitSync.branches(projectPath: project.path)) ?? []
    }

    /// `force` also deletes the changes that are not committed.
    func removeWorktree(_ target: EditorTarget, force: Bool = false) async {
        await stopEditor(for: target)
        do {
            try await runner.runChecked("git", WorktreePlanner.removeArguments(for: target, force: force))
        } catch {
            errorMessage = error.localizedDescription
        }
        if selectedPath == target.path { selectedPath = nil }
        await refresh()
    }

    /// Stops the editors of `project`, then moves its worktrees and its folder to the Trash.
    func deleteProject(_ project: Project) async {
        let targets = project.worktrees + [project.mainCheckout]
        for target in targets { await stopEditor(for: target) }
        if let selectedPath, targets.contains(where: { $0.path == selectedPath }) { self.selectedPath = nil }
        do {
            // The worktrees first: without the project folder, git cannot tell what is in them.
            for target in targets {
                try FileManager.default.trashItem(at: URL(fileURLWithPath: target.path), resultingItemURL: nil)
            }
        } catch {
            errorMessage = error.localizedDescription
        }
        await refresh()
    }

    func chooseWorkspaceRoot() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.prompt = "Use as Workspace"
        panel.message = "Select the folder that holds your projects and the worktrees folder."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        settings.workspaceRootPath = url.path
        Task { await refresh() }
    }
}
