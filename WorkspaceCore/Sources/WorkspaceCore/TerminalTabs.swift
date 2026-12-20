import Foundation

/// The tabs of the terminal view of one target. A tab shows one pane, or more panes side by side after a split.
public struct TerminalTabs<Pane> {
    public struct Tab: Identifiable {
        public let id: String
        public var panes: [Pane]
    }

    public private(set) var tabs: [Tab] = []
    public var selectedID: String?

    public init() {}

    public var allPanes: [Pane] { tabs.flatMap(\.panes) }

    /// Adds a tab with `pane` and selects it.
    public mutating func add(_ pane: Pane, id: String = UUID().uuidString) {
        tabs.append(Tab(id: id, panes: [pane]))
        selectedID = id
    }

    /// Adds `pane` next to the panes of the selected tab.
    public mutating func split(adding pane: Pane) {
        guard let index = tabs.firstIndex(where: { $0.id == selectedID }) else { return add(pane) }
        tabs[index].panes.append(pane)
    }

    /// Removes the tab `id`, and returns its panes so that the caller can end their shells.
    public mutating func removeTab(_ id: String) -> [Pane] {
        guard let tab = tabs.first(where: { $0.id == id }) else { return [] }
        selectedID = ListSelection.afterRemoving(id, from: tabs.map(\.id), selected: selectedID)
        tabs.removeAll { $0.id == id }
        return tab.panes
    }

    /// Removes the panes that match, and the tabs that have no pane after that. Returns the removed panes.
    public mutating func removePanes(where matches: (Pane) -> Bool) -> [Pane] {
        var removed: [Pane] = []
        for index in tabs.indices {
            removed += tabs[index].panes.filter(matches)
            tabs[index].panes.removeAll(where: matches)
        }
        for tab in tabs where tab.panes.isEmpty {
            _ = removeTab(tab.id)
        }
        return removed
    }
}
