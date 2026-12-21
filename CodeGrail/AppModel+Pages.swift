import Foundation
import WorkspaceCore

/// The pages of the main window that are not a project or a folder: the settings, and the sub views with **Back**.
extension AppModel {
    nonisolated static let settingsSelection = "settings"

    var showsSettings: Bool { selectedPath == Self.settingsSelection }

    func showSettings() { selectedPath = Self.settingsSelection }

    /// The project of **Network Access** when it shows on the overview of a folder.
    var shownNetworkAccessPath: String? {
        guard let path = networkAccessPath else { return nil }
        if let target = selectedTarget, target.projectPath == path,
           terminals.shownView(for: target.path, default: defaultView(for: target.path)) == .overview { return path }
        return nil
    }

    /// The folder of **Folder Sizes** when it shows on the overview of the folder.
    var shownFolderSizesPath: String? {
        guard let path = folderSizesPath, path == selectedPath,
              terminals.shownView(for: path, default: defaultView(for: path)) == .overview else { return nil }
        return path
    }

    /// `true` while a sub view shows in place of the content, with **Back** at the top.
    var showsSubView: Bool {
        showsPrerequisites || newWorktreeRequest != nil || showsCloneProject || editedGroup != nil
            || shownNetworkAccessPath != nil || shownFolderSizesPath != nil
    }

    /// **Back**: closes the sub view that shows. Its order is the order of the views in `EditorArea`.
    func closeSubView() {
        if showsPrerequisites { showsPrerequisites = false }
        else if newWorktreeRequest != nil { newWorktreeRequest = nil }
        else if showsCloneProject { showsCloneProject = false; pendingClone = nil }
        else if editedGroup != nil { editedGroup = nil }
        else if shownNetworkAccessPath != nil { networkAccessPath = nil }
        else { folderSizesPath = nil }
    }

    /// A new selection in the sidebar closes all sub views.
    func closeSubViews() {
        showsPrerequisites = false
        newWorktreeRequest = nil
        showsCloneProject = false
        pendingClone = nil
        editedGroup = nil
        networkAccessPath = nil
        folderSizesPath = nil
    }
}
