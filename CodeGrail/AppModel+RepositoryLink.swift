import Foundation
import WorkspaceCore

/// The links of **Open with GitHub Desktop** on github.com, and the addresses of **Clone a Repository** on **Home**.
extension AppModel {
    func open(_ url: URL) {
        if let link = RepositoryLink(url) { open(link) }
    }

    /// Selects the folder or the project of the link. A repository without a clone shows with its options and **Clone**.
    /// With `ownFolder`, another project with the same name does not count, so the repository gets its own folder.
    func open(_ link: RepositoryLink, ownFolder: Bool = false) {
        Task {
            // The link can start the app, before the first scan of the workspace.
            if snapshot == nil { await refresh() }
            guard let snapshot else { return errorMessage = "Select a workspace folder, then open the link again." }
            let link = ownFolder ? await link.withFreeFolder(in: snapshot, runner: runner) : link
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
