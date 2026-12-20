import SwiftUI
import WorkspaceCore

/// **Open Quickly** (⌘G): type to find a project, a folder or a file of all projects. ↑ and ↓ select, ↩ opens.
/// It shows the projects and folders at once. Git reads the files when you start to type. After `>`, it finds actions.
struct QuickOpenView: View {
    @Environment(\.theme) private var theme
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var results: [QuickOpenItem] = []
    /// Reads the files of all folders once, at the first key.
    @State private var files: Task<[QuickOpenItem], Never>?
    @State private var searching = false
    @State private var selected = 0
    /// `true` after **Claude in VS Code…**: the list shows the folders, and a folder opens its Claude tab.
    @State private var picksClaudeFolder = false
    @FocusState private var focused: Bool

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField(picksClaudeFolder ? "Folder for Claude" : "Project, folder or file. Type > for actions.", text: $query)
                    .textFieldStyle(.plain)
                    .font(.title3)
                    .focused($focused)
                    .onSubmit(openSelected)
                if searching { ProgressView().controlSize(.small).help("Git reads the files of all folders") }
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
                if results.isEmpty, !query.isEmpty, !searching {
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
        .task(id: query) { await search(query) }
        .onDisappear {
            files?.cancel()
            // So that the next ⌘G shows the list again, also when something else closed it.
            model.showsQuickOpen = false
        }
    }

    private func search(_ query: String) async {
        if picksClaudeFolder {
            let folders = (model.snapshot.map(QuickOpen.items(of:)) ?? []).filter { $0.kind == .folder }
            results = QuickOpen.matches(folders, query: query)
            selected = 0
            return
        }
        if let actionQuery = QuickOpen.actionQuery(query) {
            results = QuickOpen.matches(QuickOpen.items(of: model.quickActions), query: actionQuery)
            selected = 0
            searching = false
            return
        }
        let folders = model.snapshot.map(QuickOpen.items(of:)) ?? []
        results = QuickOpen.matches(folders, query: query)
        selected = 0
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
        selected = 0
        searching = false
    }

    private func row(_ item: QuickOpenItem, selected: Bool) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon(item.kind))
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

    private func icon(_ kind: QuickOpenItem.Kind) -> String {
        switch kind {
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
        if item.action == .claudeInEditor {
            picksClaudeFolder = true
            // The new query starts the search of the folders.
            query = ""
            return
        }
        if picksClaudeFolder {
            dismiss()
            model.openClaude(path: item.selection)
            return
        }
        // The sheet runs the action when it closes.
        model.pendingQuickAction = item.action
        dismiss()
        if item.action == nil { model.quickOpen(item) }
    }
}
