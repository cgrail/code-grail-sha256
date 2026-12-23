import Foundation
import WorkspaceCore

/// Fetches the projects and moves branches forward to their upstream branches.
extension AppModel {
    /// Fetches each project, then counts the commits of each branch against its upstream branch.
    /// With `updatesBranches`, or the setting, it moves each branch forward that has no own commits.
    func fetchAll(updatesBranches: Bool = false) async {
        guard let snapshot, !isFetching else { return }
        isFetching = true
        defer { isFetching = false }
        for project in snapshot.projects {
            // Offline or without access the fetch fails. The counts then come from the last fetch.
            try? await gitSync.fetch(projectPath: project.path)
            await loadPullRequests(of: project.path)
            for target in [project.mainCheckout] + project.worktrees {
                var sync = await gitSync.status(of: target)
                let changedFiles = settings.updatesAutomatically(target.path)
                    ? (try? await WorkingChanges(runner: runner).files(in: target.path))?.count : nil
                // Git refuses when changes are in the way. The next fetch tries again, with no message.
                if updatesBranches || settings.updatesAfterFetch(target.path, changedFiles: changedFiles),
                   sync?.canFastForward == true,
                   (try? await gitSync.update(target)) != nil {
                    sync = await gitSync.status(of: target)
                }
                branchSyncs[target.path] = sync
            }
        }
        fetchCount += 1
    }

    /// Reads the open pull requests of the project. Without GitHub, the list is empty.
    func loadPullRequests(of projectPath: String) async {
        openPullRequests[projectPath] = await HomeFeed(runner: runner).openPullRequests(of: projectPath, limit: 50) ?? []
    }

    /// The ways to make a worktree for the project. **Pull Request** needs an open pull request.
    func newWorktreeModes(projectPath: String) -> [NewWorktreeMode] {
        NewWorktreeMode.allCases.filter { $0 != .pullRequest || !(openPullRequests[projectPath] ?? []).isEmpty }
    }

    /// Fetches, then moves the branch of `target` forward to its upstream branch.
    func update(_ target: EditorTarget) async {
        do {
            try await gitSync.fetch(projectPath: target.projectPath)
            try await gitSync.update(target)
        } catch {
            errorMessage = error.localizedDescription
        }
        branchSyncs[target.path] = await gitSync.status(of: target)
    }

    /// Pushes the branch of `target`. A branch without an upstream branch gets one on `origin`.
    func push(_ target: EditorTarget) async {
        do {
            try await gitSync.push(target, hasUpstream: branchSyncs[target.path] != nil)
        } catch {
            errorMessage = error.localizedDescription
        }
        await refreshSync(of: target)
    }

    /// Counts the commits of the branch against its upstream branch again, without a fetch. Git reads only the folder.
    func refreshSync(of target: EditorTarget) async {
        branchSyncs[target.path] = await gitSync.status(of: target)
    }

    /// Fetches, then brings the branch of `target` up to date with the main branch with `action`.
    func sync(_ target: EditorTarget, with main: String, _ action: MainSyncAction) async {
        do {
            try await gitSync.fetch(projectPath: target.projectPath)
            try await gitSync.sync(target, with: main, action)
        } catch {
            errorMessage = error.localizedDescription
        }
        branchSyncs[target.path] = await gitSync.status(of: target)
    }

    /// Counts the changed files of each target every 10 seconds, because the container can change files at any time.
    func watchChangedFiles() {
        Task { [weak self] in
            while true {
                await self?.countChangedFiles()
                try? await Task.sleep(for: .seconds(10))
            }
        }
    }

    private func countChangedFiles() async {
        let changes = WorkingChanges(runner: runner)
        for target in (snapshot?.projects ?? []).flatMap({ [$0.mainCheckout] + $0.worktrees }) {
            changedFileCounts[target.path] = (try? await changes.files(in: target.path))?.count
        }
    }
}
