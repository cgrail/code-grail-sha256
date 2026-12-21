import SwiftUI

/// The search field at the right of the toolbar, like in the Finder. A click shows **Open Quickly** below the field.
/// ⌘G shows the same search in the middle of the window.
struct ToolbarSearchField: View {
    @Environment(AppModel.self) private var model
    @State private var showsResults = false

    var body: some View {
        Button { showsResults = true } label: {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                // A Spacer in a toolbar item turns the item into a flexible space, so the text takes the free width.
                Text("Search").frame(maxWidth: .infinity, alignment: .leading)
                Text("⌘G").font(.caption.monospaced())
            }
            .foregroundStyle(.secondary)
            .padding(.horizontal, 8)
            .frame(width: 220, height: 24)
            .background(.quaternary.opacity(0.6), in: RoundedRectangle(cornerRadius: 7))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Find a project, a folder, a file or an action (⌘G)")
        .accessibilityLabel("Search")
        .popover(isPresented: $showsResults, arrowEdge: .bottom) {
            QuickOpenView(size: CGSize(width: 440, height: 360))
        }
        // An action that opens a sub view runs after the list closes, like after ⌘G.
        .onChange(of: showsResults) { if !showsResults { model.runPendingQuickAction() } }
    }
}
