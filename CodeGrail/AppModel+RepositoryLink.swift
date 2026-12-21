import Foundation
import WorkspaceCore

/// The links of **Open with GitHub Desktop** on github.com.
extension AppModel {
    /// Selects the folder or the project of the link. For a repository without a clone, a bar asks to clone it.
    func open(_ url: URL) {
        guard let link = RepositoryLink(url) else { return }
        Task {
            // The link can start the app, before the first scan of the workspace.
            if snapshot == nil { await refresh() }
            guard let snapshot else { return errorMessage = "Select a workspace folder, then open the link again." }
            if let selection = link.selection(in: snapshot) {
                selectedPath = selection
            } else {
                pendingClone = link.repository
            }
        }
    }

    /// **Clone** in the bar of a link.
    func clonePending() {
        guard let repository = pendingClone else { return }
        isCloningPending = true
        Task {
            do {
                try await cloneProject(repository)
            } catch {
                errorMessage = error.localizedDescription
            }
            isCloningPending = false
            pendingClone = nil
        }
    }
}
