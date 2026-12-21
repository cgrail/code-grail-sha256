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
           terminals.shownView(for: target.path, default: settings.defaultView) == .overview { return path }
        return nil
    }
}
