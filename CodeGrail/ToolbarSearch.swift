import SwiftUI
import WorkspaceCore

/// The search field at the right of the toolbar, like in the Finder: a real text field.
/// The results of **Open Quickly** show below the field, as its suggestions. ↑ and ↓ select, ↩ opens.
/// ⌘G shows the same search in the middle of the window.
struct ToolbarSearch: ViewModifier {
    @Environment(AppModel.self) private var model
    @State private var query = ""
    @State private var search = QuickOpenSearch()
    /// The most results below the field. Type more to find the others.
    private static let limit = 12

    func body(content: Content) -> some View {
        content
            .searchable(text: $query, placement: .toolbar, prompt: "Search  ⌘G")
            .searchSuggestions {
                ForEach(Array(search.results.prefix(Self.limit).enumerated()), id: \.element.id) { index, item in
                    Label("\(item.title)   \(item.detail)", systemImage: QuickOpenView.icon(item.kind))
                        .searchCompletion(QuickOpen.completion(index: index))
                }
            }
            .task(id: query) {
                guard QuickOpen.pickedIndex(query) == nil else { return }
                await search.search(query, model: model)
            }
            // A picked suggestion puts its completion into the field.
            .onChange(of: query) {
                if let index = QuickOpen.pickedIndex(query) { open(index) }
            }
            // ↩ without a picked suggestion opens the first result.
            .onSubmit(of: .search) {
                if !query.isEmpty, QuickOpen.pickedIndex(query) == nil { open(0) }
            }
    }

    private func open(_ index: Int) {
        let results = search.results
        query = ""
        search.reset()
        guard results.indices.contains(index) else { return }
        let item = results[index]
        if let action = item.action {
            model.pendingQuickAction = action
            model.runPendingQuickAction()
        } else {
            model.quickOpen(item)
        }
    }
}
