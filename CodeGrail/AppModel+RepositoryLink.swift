import Foundation
import WorkspaceCore

/// The links of **Open with GitHub Desktop** on github.com, and the addresses of **Clone a Repository** on **Home**.
extension AppModel {
    func open(_ url: URL) {
        if let link = RepositoryLink(url) { open(link) }
    }

    /// Selects the folder or the project of the link. A repository without a clone shows with its options and **Clone**.
    func open(_ link: RepositoryLink) {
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

    /// Shows the clone view with only `repository`, from a link or from **Home**.
    func showClone(_ repository: GitHubRepository) {
        closeSubViews()
        pendingClone = repository
        showsCloneProject = true
    }
}
