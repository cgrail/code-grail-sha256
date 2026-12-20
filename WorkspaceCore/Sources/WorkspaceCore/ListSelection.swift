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
}
