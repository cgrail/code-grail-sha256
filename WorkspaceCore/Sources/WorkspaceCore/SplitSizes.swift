import Foundation

/// The sizes of the panes of a split, as shares of the whole length that add up to 1.
public enum SplitSizes {
    public static func equal(_ count: Int) -> [Double] {
        Array(repeating: 1 / Double(max(count, 1)), count: count)
    }

    /// The length of a pane that the user can drag: `dragged`, or `standard` when `dragged` is 0 or less.
    /// The length stays between `minimum` and `maximum`. When the window is too small for both, `minimum` wins.
    public static func length(dragged: Double, standard: Double, minimum: Double, maximum: Double) -> Double {
        min(max(dragged > 0 ? dragged : standard, minimum), max(minimum, maximum))
    }

    /// Moves the divider after pane `index` by `delta`, a share of the whole length.
    /// The two panes next to the divider keep at least `minimum` each. The other panes keep their size.
    public static func moving(_ sizes: [Double], divider index: Int, by delta: Double, minimum: Double) -> [Double] {
        guard index >= 0, index + 1 < sizes.count else { return sizes }
        let pair = sizes[index] + sizes[index + 1]
        guard pair >= 2 * minimum else { return sizes }
        var result = sizes
        result[index] = min(max(sizes[index] + delta, minimum), pair - minimum)
        result[index + 1] = pair - result[index]
        return result
    }
}
