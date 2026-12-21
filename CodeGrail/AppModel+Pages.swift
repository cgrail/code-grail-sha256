import Foundation
import WorkspaceCore

/// The pages of the main window that are not a project or a folder: the settings, and the sub views with **Back**.
extension AppModel {
    nonisolated static let settingsSelection = "settings"

    var showsSettings: Bool { selectedPath == Self.settingsSelection }

    func showSettings() { selectedPath = Self.settingsSelection }

    /// The project of **Network Access** when it shows on the page of the project or on the overview of a folder.
    var shownNetworkAccessPath: String? {
        guard let path = networkAccessPath else { return nil }
        if let project = selectedProject, project.path == path, shownView != .history { return path }
        if let target = selectedTarget, target.projectPath == path,
           terminals.shownView(for: target.path, default: defaultView(for: target.path)) == .overview { return path }
        return nil
    }

    /// `true` while a sub view shows in place of the content, with **Back** at the top.
    var showsSubView: Bool {
        showsPrerequisites || newWorktreeRequest != nil || showsCloneProject || editedGroup != nil || shownNetworkAccessPath != nil
    }

    /// **Back**: closes the sub view that shows. Its order is the order of the views in `EditorArea`.
    func closeSubView() {
        if showsPrerequisites { showsPrerequisites = false }
        else if newWorktreeRequest != nil { newWorktreeRequest = nil }
        else if showsCloneProject { showsCloneProject = false; pendingClone = nil }
        else if editedGroup != nil { editedGroup = nil }
        else { networkAccessPath = nil }
    }

    /// A new selection in the sidebar closes all sub views.
    func closeSubViews() {
        showsPrerequisites = false
        newWorktreeRequest = nil
        showsCloneProject = false
        pendingClone = nil
        editedGroup = nil
        networkAccessPath = nil
    }
}
