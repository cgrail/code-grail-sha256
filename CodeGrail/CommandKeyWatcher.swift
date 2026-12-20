import AppKit
import SwiftUI

extension View {
    /// Sets `isDown` while the Command key is held down in the app, to show the shortcuts ⌘1 to ⌘3.
    func watchesCommandKey(_ isDown: Binding<Bool>) -> some View {
        modifier(CommandKeyWatcher(isDown: isDown))
    }
}

private struct CommandKeyWatcher: ViewModifier {
    @Binding var isDown: Bool
    @State private var monitor: Any?

    func body(content: Content) -> some View {
        content
            .onAppear {
                monitor = monitor ?? NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { event in
                    isDown = event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command
                    return event
                }
            }
            .onDisappear {
                if let monitor { NSEvent.removeMonitor(monitor) }
                monitor = nil
                isDown = false
            }
            // ⌘⇥ to another app: the app does not see the key go up.
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.didResignActiveNotification)) { _ in
                isDown = false
            }
    }
}
