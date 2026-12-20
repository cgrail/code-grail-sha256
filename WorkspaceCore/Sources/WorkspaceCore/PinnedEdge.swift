import CoreGraphics

/// The edge of a list where a copy of the selected row stays while the row itself is out of view.
public enum PinnedEdge: Sendable {
    case top
    case bottom

    /// The edge that the row scrolled past, or `nil` while the list shows a part of the row or has no size yet.
    public static func of(row: CGRect, in list: CGRect) -> PinnedEdge? {
        guard !list.isEmpty else { return nil }
        if row.maxY <= list.minY + 1 { return .top }
        if row.minY >= list.maxY - 1 { return .bottom }
        return nil
    }

    /// The edge for a row that the list took away, for example because of a filter: the edge that the row was nearer to.
    public static func afterHiding(row: CGRect, in list: CGRect) -> PinnedEdge {
        row.midY < list.midY ? .top : .bottom
    }
}
