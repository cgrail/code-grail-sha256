import SwiftUI
import WorkspaceCore

/// The saved lists of **Overview** and of the page of a project.
extension AppModel {
    /// Saves only a change, because the pages read their lists again every 5 seconds.
    func updateOverview(_ path: String, _ change: (inout OverviewContent) -> Void) {
        var content = overviews[path]
        change(&content)
        if content != overviews[path] { overviews[path] = content }
    }

    /// The owner and the host of a project that is not the user's own, for example "Codeberg on codeberg.org".
    func context(of project: Project) -> String? {
        project.remote?.context(gitHubOwners: home.gitHubOwners ?? [])
    }

    /// The commits of the history card, for `readsHistory`.
    func overviewCommits(_ path: String) -> Binding<[Commit]> {
        Binding { self.overviews[path].commits } set: { commits in
            self.updateOverview(path) { $0.commits = Array(commits.prefix(OverviewContent.shownCommits)) }
        }
    }
}
