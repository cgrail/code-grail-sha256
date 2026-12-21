import AppKit
import SwiftUI
import WorkspaceCore

/// The app that macOS opens for the links of **Open with GitHub Desktop** on github.com. macOS has no setting for it,
/// so the app sets it. Each app that can open the links is in the list, also GitHub Desktop to switch back.
struct RepositoryLinkSetting: View {
    @Environment(AppModel.self) private var model
    @State private var apps: [URL] = []
    @State private var current: URL?
    private let link = URL(string: RepositoryLink.scheme + "://openRepo")!

    var body: some View {
        Picker("Open with GitHub Desktop opens", selection: Binding(get: { current }, set: { $0.map(use) })) {
            if current == nil { Text("No app").tag(URL?.none) }
            ForEach(apps, id: \.self) { Text(title(of: $0)).tag(Optional($0)) }
        }
        .onAppear(perform: load)
    }

    /// The name of the app, with its folder when two apps have the same name, like a build of Code Grail in Xcode.
    private func title(of app: URL) -> String {
        let name = FileManager.default.displayName(atPath: app.path)
        let twice = apps.filter { FileManager.default.displayName(atPath: $0.path) == name }.count > 1
        return twice ? name + " – " + (app.deletingLastPathComponent().path as NSString).abbreviatingWithTildeInPath : name
    }

    private func load() {
        apps = NSWorkspace.shared.urlsForApplications(toOpen: link)
        current = NSWorkspace.shared.urlForApplication(toOpen: link)
    }

    private func use(_ app: URL) {
        Task {
            do {
                try await NSWorkspace.shared.setDefaultApplication(at: app, toOpenURLsWithScheme: RepositoryLink.scheme)
            } catch {
                model.errorMessage = "macOS did not change the app for the links: " + error.localizedDescription
            }
            load()
        }
    }
}
