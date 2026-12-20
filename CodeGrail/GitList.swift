import SwiftUI

/// The panes of **Git** that the keyboard moves between with ← and →, like the columns of the Finder.
/// From **Changed files**, → goes into the diff, and Esc goes back.
enum GitPane: Hashable {
    case history
    case files
    case diff
}

/// A column of **Git**: rows that the app selects and draws itself.
/// No native list: it draws its selection outside the rows. The arrow keys come from `onArrowKeys`.
/// It scrolls to `selection` when it changes, and again each time `reveals` grows.
struct GitList<Item: Identifiable, Row: View>: View where Item.ID == String {
    let items: [Item]
    let selection: String?
    var reveals = 0
    @ViewBuilder let row: (Item) -> Row

    var body: some View {
        ScrollViewReader { reader in
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(items) { item in row(item).id(item.id) }
                }
            }
            .task(id: [selection ?? "", String(reveals)]) {
                guard let selection else { return }
                reader.scrollTo(selection)
                // Again when the rows have their place, for a selection from Overview.
                try? await Task.sleep(for: .milliseconds(50))
                if !Task.isCancelled { reader.scrollTo(selection) }
            }
        }
    }
}

extension View {
    /// The line under a row.
    func gitSeparator() -> some View {
        overlay(alignment: .bottom) { Color(nsColor: .separatorColor).frame(height: 1) }
    }
}
