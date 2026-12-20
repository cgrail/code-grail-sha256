import AppKit
import SwiftUI
import WorkspaceCore

/// Shows panes side by side or one above the other, with dividers that the user can drag.
/// The panes start with equal sizes, and again when a pane comes or goes.
/// During a drag only the divider moves. The panes get the new size when the drag ends: a terminal that
/// gets many sizes in a short time leaves copies of the prompt.
struct DraggableSplit<Content: View>: View {
    let axis: Axis
    /// One ID for each pane. A change of the IDs makes the sizes equal again.
    let ids: [String]
    @ViewBuilder let content: (Int) -> Content

    @State private var saved: (ids: [String], sizes: [Double]) = ([], [])
    /// The divider that the user drags, and the sizes that the panes get when the drag ends.
    @State private var drag: (divider: Int, sizes: [Double])?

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
        Rectangle()
            .fill(Color(nsColor: .separatorColor))
            .frame(width: axis == .horizontal ? Self.dividerWidth : nil, height: axis == .vertical ? Self.dividerWidth : nil)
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
                        .onChanged { value in
                            let moved = axis == .horizontal ? value.translation.width : value.translation.height
                            drag = (index, SplitSizes.moving(sizes, divider: index, by: moved / usable,
                                                             minimum: min(Self.minimumLength / usable, 0.5)))
                        }
                        .onEnded { _ in
                            if let drag { saved = (ids, drag.sizes) }
                            drag = nil
                        })
            }
            .offset(dragOffset(of: index, sizes: sizes, usable: usable))
            .zIndex(1)
    }

    /// How far the dragged divider moved from its place.
    private func dragOffset(of index: Int, sizes: [Double], usable: CGFloat) -> CGSize {
        guard let drag, drag.divider == index else { return .zero }
        let moved = usable * (drag.sizes[index] - sizes[index])
        return axis == .horizontal ? CGSize(width: moved, height: 0) : CGSize(width: 0, height: moved)
    }
}
