import Foundation

/// The filter fields of the sidebar and of **History**. An empty filter finds all. Case and accents do not count.
extension Project {
    /// All targets when the project name matches, else the targets whose folder or branch matches.
    public func targets(matching filter: String) -> [EditorTarget] {
        let all = [mainCheckout] + worktrees
        let filter = filter.trimmingCharacters(in: .whitespaces)
        guard !filter.isEmpty, !name.localizedStandardContains(filter) else { return all }
        return all.filter { $0.name.localizedStandardContains(filter) || ($0.branch?.localizedStandardContains(filter) ?? false) }
    }
}

extension Commit {
    /// The message matches, or the commit ID starts with the filter.
    public func matches(_ filter: String) -> Bool {
        let filter = filter.trimmingCharacters(in: .whitespaces)
        return filter.isEmpty || subject.localizedStandardContains(filter) || hash.hasPrefix(filter.lowercased())
    }
}

/// The filter field that **Edit > Find** (⌘F) moves the keyboard focus to.
public enum FindTarget: Sendable {
    case sidebar
    case history

    /// **Filter messages** while **Git** shows, unless the sidebar has the keyboard focus. Else the sidebar filter.
    public static func of(sidebarFocused: Bool, shownView: WorkView?) -> FindTarget {
        !sidebarFocused && shownView == .history ? .history : .sidebar
    }
}
