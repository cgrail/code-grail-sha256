import AppKit
import SwiftUI

/// The arrow keys, and Esc, which leaves a pane that the arrow keys scroll.
enum ArrowKey {
    case up, down, left, right, escape
}

/// Gives the arrow keys of the window to `handle`, also while the user holds a key down.
/// Only while no view has the keyboard focus, so that the sidebar and text fields keep their keys.
/// To get the keys, call `NSApp.keyWindow?.makeFirstResponder(nil)`, for example when the user clicks a row.
/// Keys with Command, Option, Control or Shift stay with the window.
/// `handle` returns `false` for a key that it does not use.
/// It uses no SwiftUI focus, because code cannot move that focus from one list to the other.
struct ArrowKeyMonitor: NSViewRepresentable {
    let handle: (ArrowKey) -> Bool

    func makeNSView(context: Context) -> ArrowKeyView {
        let view = ArrowKeyView()
        view.handle = handle
        return view
    }

    func updateNSView(_ view: ArrowKeyView, context: Context) {
        view.handle = handle
    }
}

final class ArrowKeyView: NSView {
    var handle: (ArrowKey) -> Bool = { _ in false }
    private var monitor: Any?

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        guard window != nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            // assumeIsolated returns only Sendable values, and NSEvent is not Sendable.
            let handled = MainActor.assumeIsolated {
                guard let self, let key = self.key(for: event) else { return false }
                return self.handle(key)
            }
            return handled ? nil : event
        }
    }

    private func key(for event: NSEvent) -> ArrowKey? {
        guard event.window === window,
              event.modifierFlags.intersection([.command, .option, .control, .shift]).isEmpty,
              window?.firstResponder == nil || window?.firstResponder === window else { return nil }
        switch event.specialKey {
        case .upArrow: return .up
        case .downArrow: return .down
        case .leftArrow: return .left
        case .rightArrow: return .right
        default: return event.charactersIgnoringModifiers == "\u{1b}" ? .escape : nil
        }
    }
}

extension View {
    /// Takes the arrow keys of the window while the view shows. See `ArrowKeyMonitor`.
    func onArrowKeys(_ handle: @escaping (ArrowKey) -> Bool) -> some View {
        background(ArrowKeyMonitor(handle: handle))
    }
}
