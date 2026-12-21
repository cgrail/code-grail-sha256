import AppKit
import GhosttyKit

/// Text that the app types into the terminal, like a command of a button.
extension TerminalSurfaceView {
    /// Types `text` like a paste: the shell gets no Return, so the user can check the text first.
    func type(_ text: String) {
        guard let surface else { return }
        text.withCString { ghostty_surface_text(surface, $0, UInt(text.utf8.count)) }
    }

    /// Presses Return, like the user. Return in `type` would be part of the paste and not run the command.
    func pressReturn() {
        guard let surface else { return }
        var key = ghostty_input_key_s()
        key.keycode = 36 // kVK_Return
        key.unshifted_codepoint = 13
        for action in [GHOSTTY_ACTION_PRESS, GHOSTTY_ACTION_RELEASE] {
            key.action = action
            _ = ghostty_surface_key(surface, key)
        }
    }
}
