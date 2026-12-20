import Foundation

/// The tabs of the terminal view of one target. A tab shows one pane, or more panes after a split:
/// columns from left to right, and in each column panes from top to bottom.
public struct TerminalTabs<Pane> {
    public struct Tab: Identifiable {
        public let id: String
        public var columns: [[Pane]]

        /// The panes column by column, each column from top to bottom.
        public var panes: [Pane] { columns.flatMap { $0 } }
    }

    public private(set) var tabs: [Tab] = []
    public var selectedID: String?

    public init() {}

    public var allPanes: [Pane] { tabs.flatMap(\.panes) }

    public var selectedTab: Tab? { tabs.first { $0.id == selectedID } }

    /// Adds a tab with `pane` and selects it.
    public mutating func add(_ pane: Pane, id: String = UUID().uuidString) {
        tabs.append(Tab(id: id, columns: [[pane]]))
        selectedID = id
    }

    /// Adds `pane` to the selected tab, next to the pane that `isFocused` finds, else next to the last pane:
    /// to the right in a new column, or with `down` below it in the same column.
    public mutating func split(adding pane: Pane, down: Bool = false, nextTo isFocused: (Pane) -> Bool = { _ in false }) {
        guard let index = tabs.firstIndex(where: { $0.id == selectedID }) else { return add(pane) }
        var columns = tabs[index].columns
        let column = columns.firstIndex { $0.contains(where: isFocused) } ?? columns.count - 1
        if down {
            let row = columns[column].firstIndex(where: isFocused) ?? columns[column].count - 1
            columns[column].insert(pane, at: row + 1)
        } else {
            columns.insert([pane], at: column + 1)
        }
        tabs[index].columns = columns
    }

    /// Removes the tab `id`, and returns its panes so that the caller can end their shells.
    public mutating func removeTab(_ id: String) -> [Pane] {
        guard let tab = tabs.first(where: { $0.id == id }) else { return [] }
        selectedID = ListSelection.afterRemoving(id, from: tabs.map(\.id), selected: selectedID)
        tabs.removeAll { $0.id == id }
        return tab.panes
    }

    /// Removes the panes that match, the columns and the tabs that have no pane after that. Returns the removed panes.
    public mutating func removePanes(where matches: (Pane) -> Bool) -> [Pane] {
        var removed: [Pane] = []
        for index in tabs.indices {
            removed += tabs[index].panes.filter(matches)
            tabs[index].columns = tabs[index].columns.map { $0.filter { !matches($0) } }.filter { !$0.isEmpty }
        }
        for tab in tabs where tab.panes.isEmpty {
            _ = removeTab(tab.id)
        }
        return removed
    }
}
