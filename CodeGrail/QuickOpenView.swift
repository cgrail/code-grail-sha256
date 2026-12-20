import SwiftUI
import WorkspaceCore

/// **Open Quickly** (⌘G): type to find a project, a folder or a file of all projects. ↑ and ↓ select, ↩ opens.
struct QuickOpenView: View {
    @Environment(\.theme) private var theme
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var files: [QuickOpenItem] = []
    @State private var loading = true
    @State private var selected = 0
    @FocusState private var focused: Bool

    // shortcut: matches all files at each key press; keep the lowercased names if it gets slow with many folders.
    private var results: [QuickOpenItem] {
        QuickOpen.matches((model.snapshot.map(QuickOpen.items(of:)) ?? []) + files, query: query)
    }

    var body: some View {
        let results = results
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Project, folder or file", text: $query)
                    .textFieldStyle(.plain)
                    .font(.title3)
                    .focused($focused)
                    .onSubmit { open(results) }
                if loading { ProgressView().controlSize(.small).help("Git reads the files of all folders") }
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
                if results.isEmpty, !query.isEmpty, !loading {
                    Text("Nothing matches.").foregroundStyle(.secondary)
                }
            }
        }
        .frame(width: 620, height: 420)
        .onAppear { focused = true }
        .onChange(of: query) { selected = 0 }
        .onKeyPress(.downArrow) { move(1, in: results) }
        .onKeyPress(.upArrow) { move(-1, in: results) }
        .onExitCommand { dismiss() }
        .task {
            files = await model.quickOpenFiles()
            loading = false
        }
    }

    private func row(_ item: QuickOpenItem, selected: Bool) -> some View {
        HStack(spacing: 10) {
            Image(systemName: item.kind == .project ? "book.closed" : item.kind == .folder ? "arrow.triangle.branch" : "doc")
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

    private func move(_ step: Int, in results: [QuickOpenItem]) -> KeyPress.Result {
        guard !results.isEmpty else { return .ignored }
        selected = min(max(selected + step, 0), results.count - 1)
        return .handled
    }

    private func open(_ results: [QuickOpenItem]) {
        guard results.indices.contains(selected) else { return }
        open(results[selected])
    }

    private func open(_ item: QuickOpenItem) {
        dismiss()
        model.quickOpen(item)
    }
}
