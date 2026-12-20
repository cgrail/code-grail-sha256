import AppKit
import SwiftUI

// shortcut: these helpers reach into the AppKit scroll views of SwiftUI, because SwiftUI cannot force scroll bars
// on macOS, and can tie two scroll positions together only from macOS 15. Use SwiftUI when the app needs macOS 15.

/// Keeps the scroll bars of the scroll view around it visible, so that the reader sees that long lines go on.
/// Overlay scroll bars of macOS show only while the view scrolls. With a `sync`, the scroll view also scrolls
/// with the other scroll views of the sync.
struct VisibleScrollBars: NSViewRepresentable {
    var sync: ScrollSync?

    func makeNSView(context: Context) -> NSView { Probe(sync: sync) }
    func updateNSView(_ nsView: NSView, context: Context) {}

    final class Probe: NSView {
        let sync: ScrollSync?

        init(sync: ScrollSync?) {
            self.sync = sync
            super.init(frame: .zero)
        }

        required init?(coder: NSCoder) { nil }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard let scrollView = enclosingScrollView else { return }
            scrollView.scrollerStyle = .legacy
            scrollView.autohidesScrollers = false
            sync?.add(scrollView)
        }
    }
}

/// Scrolls the columns of the split diff together, up and down and to the side.
@MainActor
final class ScrollSync: NSObject {
    private let scrollViews = NSHashTable<NSScrollView>.weakObjects()
    /// Set while this object moves the other columns, so that their moves do not come back.
    private var isMoving = false

    func add(_ scrollView: NSScrollView) {
        guard !scrollViews.contains(scrollView) else { return }
        scrollViews.add(scrollView)
        scrollView.contentView.postsBoundsChangedNotifications = true
        NotificationCenter.default.addObserver(self, selector: #selector(boundsChanged(_:)),
                                               name: NSView.boundsDidChangeNotification, object: scrollView.contentView)
    }

    /// Scrolls by `delta`, positive to the right and down, and stops at the edges. The other columns follow.
    /// Returns `false` when no scroll view shows.
    func scroll(by delta: CGSize) -> Bool {
        guard let scrollView = scrollViews.allObjects.first(where: { $0.window != nil }) else { return false }
        let clip = scrollView.contentView
        let down: CGFloat = scrollView.documentView?.isFlipped == false ? -1 : 1
        var origin = clip.bounds.origin
        origin.x += delta.width
        origin.y += delta.height * down
        clip.scroll(to: clip.constrainBoundsRect(NSRect(origin: origin, size: clip.bounds.size)).origin)
        scrollView.reflectScrolledClipView(clip)
        return true
    }

    @objc private func boundsChanged(_ notification: Notification) {
        guard !isMoving, let source = notification.object as? NSClipView else { return }
        isMoving = true
        defer { isMoving = false }
        for scrollView in scrollViews.allObjects where scrollView.contentView !== source {
            let clip = scrollView.contentView
            // A column with shorter lines stops at its edge.
            let origin = clip.constrainBoundsRect(NSRect(origin: source.bounds.origin, size: clip.bounds.size)).origin
            guard origin != clip.bounds.origin else { continue }
            clip.scroll(to: origin)
            scrollView.reflectScrolledClipView(clip)
        }
    }
}
