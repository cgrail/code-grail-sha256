import Foundation
import WorkspaceCore

/// The links of **Open with GitHub Desktop** on github.com.
extension AppModel {
    /// Selects the folder or the project of the link. For a repository without a clone, **Clone from GitHub** shows it.
    func open(_ url: URL) {
        guard let link = RepositoryLink(url) else { return }
        Task {
            // The link can start the app, before the first scan of the workspace.
            if snapshot == nil { await refresh() }
            guard let snapshot else { return errorMessage = "Select a workspace folder, then open the link again." }
            if let selection = link.selection(in: snapshot) {
                selectedPath = selection
            } else {
                showClone(link.repository)
            }
        }
    }

    /// Shows **Clone from GitHub** with only `repository`, from a link or from **Home**.
    func showClone(_ repository: GitHubRepository) {
        closeSubViews()
        pendingClone = repository
        showsCloneProject = true
    }
}
