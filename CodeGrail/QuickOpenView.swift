import SwiftUI
import WorkspaceCore

/// **Open Quickly** (⌘G): type to find a project, a folder or a file of all projects. ↑ and ↓ select, ↩ opens.
/// It shows the projects and folders at once. Git reads the files when you start to type. After `>`, it finds actions.
/// The search field of the toolbar shows the same results, from `QuickOpenSearch`.
struct QuickOpenView: View {
    @Environment(\.theme) private var theme
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var search = QuickOpenSearch()
    private var results: [QuickOpenItem] { search.results }
    @State private var selected = 0
    @FocusState private var focused: Bool

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Project, folder or file. Type > for actions.", text: $query)
                    .textFieldStyle(.plain)
                    .font(.title3)
                    .focused($focused)
                    .onSubmit(openSelected)
                if search.searching { ProgressView().controlSize(.small).help("Git reads the files of all folders") }
            }
            .padding(14)
            Divider()
            ScrollViewReader { proxy in
                List(Array(results.enumerated()), id: \.element.id) { index, item in
                    row(item, selected: index == selected)
                        .id(index)
                        .contentShape(Rectangle())
                        .onTapGesture { open(item) }
                }
                .listStyle(.plain)
                .onChange(of: selected) { proxy.scrollTo(selected) }
            }
            .overlay {
                if results.isEmpty, !query.isEmpty, !search.searching {
                    Text("Nothing matches.").foregroundStyle(.secondary)
                }
            }
        }
        .frame(width: 620, height: 420)
        .onAppear { focused = true }
        .onKeyPress(.downArrow) { move(1) }
        .onKeyPress(.upArrow) { move(-1) }
        .onExitCommand { dismiss() }
        // A new key cancels the search of the key before, so an old result never replaces a newer one.
        .task(id: query) {
            await search.search(query, model: model)
            selected = 0
        }
        .onDisappear {
            search.reset()
            // So that the next ⌘G shows the list again, also when something else closed it.
            model.showsQuickOpen = false
        }
    }

    private func row(_ item: QuickOpenItem, selected: Bool) -> some View {
        HStack(spacing: 10) {
            Image(systemName: Self.icon(item))
                .foregroundStyle(selected ? theme.onSelection : .secondary)
                .frame(width: 18)
            Text(item.title).fontWeight(.medium).lineLimit(1)
            Text(item.detail).foregroundStyle(selected ? theme.onSelection.opacity(0.8) : .secondary)
                .lineLimit(1).truncationMode(.head)
            Spacer(minLength: 0)
        }
        .padding(.vertical, 3)
        .padding(.horizontal, 6)
        .foregroundStyle(selected ? theme.onSelection : .primary)
        .background(selected ? theme.selection : .clear, in: RoundedRectangle(cornerRadius: 5))
    }

    /// The icon of the item, like in the sidebar.
    static func icon(_ item: QuickOpenItem) -> String {
        switch item.kind {
        case .page:
            switch item.selection {
            case AppModel.homeSelection: return "house"
            case AppModel.workspaceTerminalSelection: return "terminal"
            default: return "gearshape"
            }
        case .project: return "book.closed"
        case .folder: return "arrow.triangle.branch"
        case .file: return "doc"
        case .action: return "chevron.right"
        }
    }

    private func move(_ step: Int) -> KeyPress.Result {
        guard !results.isEmpty else { return .ignored }
        selected = min(max(selected + step, 0), results.count - 1)
        return .handled
    }

    private func openSelected() {
        guard results.indices.contains(selected) else { return }
        open(results[selected])
    }

    private func open(_ item: QuickOpenItem) {
        // The sheet runs the action when it closes.
        model.pendingQuickAction = item.action
        dismiss()
        if item.action == nil { model.quickOpen(item) }
    }
}
