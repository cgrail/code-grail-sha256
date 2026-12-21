import AppKit
import SwiftUI
import WorkspaceCore

/// Shows panes side by side or one above the other, with dividers that the user can drag.
/// The panes start with equal sizes, and again when a pane comes or goes.
struct DraggableSplit<Content: View>: View {
    let axis: Axis
    /// One ID for each pane. A change of the IDs makes the sizes equal again.
    let ids: [String]
    @ViewBuilder let content: (Int) -> Content

    @State private var saved: (ids: [String], sizes: [Double]) = ([], [])
    /// The sizes when the current drag started.
    @State private var sizesAtDragStart: [Double]?

    private static var dividerWidth: CGFloat { 1 }
    private static var minimumLength: CGFloat { 80 }

    var body: some View {
        GeometryReader { geometry in
            let whole = axis == .horizontal ? geometry.size.width : geometry.size.height
            let usable = max(whole - Self.dividerWidth * CGFloat(ids.count - 1), 1)
            let sizes = saved.ids == ids ? saved.sizes : SplitSizes.equal(ids.count)
            let layout = axis == .horizontal ? AnyLayout(HStackLayout(spacing: 0)) : AnyLayout(VStackLayout(spacing: 0))
            layout {
                ForEach(Array(ids.enumerated()), id: \.element) { index, _ in
                    if index > 0 { divider(after: index - 1, sizes: sizes, usable: usable) }
                    let length = usable * sizes[index]
                    content(index)
                        .frame(width: axis == .horizontal ? length : nil, height: axis == .vertical ? length : nil)
                }
            }
        }
    }

    private func divider(after index: Int, sizes: [Double], usable: CGFloat) -> some View {
        SplitDivider(axis: axis, moved: { moved in
            let start = sizesAtDragStart ?? sizes
            sizesAtDragStart = start
            saved = (ids, SplitSizes.moving(start, divider: index, by: moved / usable,
                                            minimum: min(Self.minimumLength / usable, 0.5)))
        }, ended: { sizesAtDragStart = nil })
    }
}

/// The line between two panes, which the user can drag. With the axis `.horizontal`, the panes are side by side.
/// `moved` gets the distance from the start of the drag.
struct SplitDivider: View {
    let axis: Axis
    let moved: (CGFloat) -> Void
    var ended: () -> Void = {}

    var body: some View {
        Rectangle()
            .fill(Color(nsColor: .separatorColor))
            .frame(width: axis == .horizontal ? 1 : nil, height: axis == .vertical ? 1 : nil)
            // A wider area to grab than the line.
            .overlay {
                Color.clear
                    .frame(width: axis == .horizontal ? 7 : nil, height: axis == .vertical ? 7 : nil)
                    .contentShape(Rectangle())
                    .onHover { isInside in
                        if isInside {
                            (axis == .horizontal ? NSCursor.resizeLeftRight : NSCursor.resizeUpDown).push()
                        } else {
                            NSCursor.pop()
                        }
                    }
                    .gesture(DragGesture(minimumDistance: 1, coordinateSpace: .global)
                        .onChanged { value in moved(axis == .horizontal ? value.translation.width : value.translation.height) }
                        .onEnded { _ in ended() })
            }
            .zIndex(1)
    }
}
