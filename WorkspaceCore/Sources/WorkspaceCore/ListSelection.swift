/// Keyboard selection for lists that draw their own selection.
public enum ListSelection {
    /// The ID `step` rows away from `selected`, at most the first or the last row.
    /// `above` is an item before the first row, like the changes above **History**: the user can move up to it.
    /// When `selected` is not in the list, the first row.
    public static func move(from selected: String?, by step: Int, in ids: [String], above: String? = nil) -> String? {
        let all = (above.map { [$0] } ?? []) + ids
        guard !ids.isEmpty else { return nil }
        guard let index = all.firstIndex(where: { $0 == selected }) else { return ids[0] }
        return all[min(max(index + step, 0), all.count - 1)]
    }

    /// The ID to select after `removed` leaves `ids`: `selected` if it stays, else the next row, else the row before.
    public static func afterRemoving(_ removed: String, from ids: [String], selected: String?) -> String? {
        guard selected == removed, let index = ids.firstIndex(of: removed) else { return selected }
        let rest = ids.filter { $0 != removed }
        return rest.isEmpty ? nil : rest[min(index, rest.count - 1)]
    }
}
