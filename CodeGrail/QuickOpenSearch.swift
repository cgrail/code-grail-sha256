import Foundation
import WorkspaceCore

/// The search of **Open Quickly**, for the palette of ⌘G and for the search field of the toolbar.
/// It shows the pages of the sidebar, the projects and the folders at once. Git reads the files at the first key. After `>`, it finds actions.
@MainActor
@Observable
final class QuickOpenSearch {
    private(set) var results: [QuickOpenItem] = []
    /// `true` while git reads the files or the search runs.
    private(set) var searching = false
    /// Reads the files of all folders once, at the first key.
    @ObservationIgnored private var files: Task<[QuickOpenItem], Never>?

    /// Call it in `.task(id: query)`: a new key cancels the search of the key before,
    /// so an old result never replaces a newer one.
    func search(_ query: String, model: AppModel) async {
        if let actionQuery = QuickOpen.actionQuery(query) {
            results = QuickOpen.matches(QuickOpen.items(of: model.quickActions), query: actionQuery)
            searching = false
            return
        }
        let folders = QuickOpen.pages(home: AppModel.homeSelection, terminal: AppModel.workspaceTerminalSelection,
                                      settings: AppModel.settingsSelection)
            + (model.snapshot.map(QuickOpen.items(of:)) ?? [])
        results = QuickOpen.matches(folders, query: query)
        guard !query.trimmingCharacters(in: .whitespaces).isEmpty else {
            searching = false
            return
        }
        searching = true
        // Waits for a pause in typing before it reads and searches the files.
        try? await Task.sleep(for: .milliseconds(120))
        if files == nil { files = Task { await model.quickOpenFiles() } }
        guard let files, !Task.isCancelled else { return }
        let all = folders + (await files.value)
        let found = await Task.detached(priority: .userInitiated) { QuickOpen.matches(all, query: query) }.value
        guard !Task.isCancelled else { return }
        results = found
        searching = false
    }

    /// Forgets the files, so that the next search reads them again.
    func reset() {
        files?.cancel()
        files = nil
    }
}
