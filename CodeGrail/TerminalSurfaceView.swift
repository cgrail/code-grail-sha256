import AppKit
import GhosttyKit

/// One Ghostty terminal that runs `command`. Based on the surface view of the Ghostty app for macOS.
final class TerminalSurfaceView: NSView, NSTextInputClient {
    private(set) var surface: ghostty_surface_t?
    /// libghostty closed the surface: the command ended and the user pressed a key.
    var onClose: (() -> Void)?
    /// `true` gives this terminal the keyboard when it appears in a window, for example after a split.
    var focusWhenAttached = false
    /// ⌘W in this terminal. If it is `nil`, ⌘W goes to the app menu and closes the window.
    var onCloseRequest: (() -> Void)?
    /// The shell reported a command that succeeded (`TerminalCommand.reportedCommand`).
    var onCommand: ((String) -> Void)?
    /// The user clicked a link in the terminal.
    var onOpenURL: ((String) -> Void)?
    /// A program asked for attention while the user did not look at this terminal, or the user looks at it again (`false`).
    var onAttention: ((Bool) -> Void)?

    /// Text that the input method gave during the current `keyDown`.
    private var keyText: [String]?
    private var markedText = NSMutableAttributedString()

    /// `input` is text that the terminal types after the start, like a command line with Return.
    init(command: String, workingDirectory: String? = nil, input: String? = nil) {
        super.init(frame: NSRect(x: 0, y: 0, width: 800, height: 600))
        guard let app = GhosttyRuntime.shared.app else { return }
        var config = ghostty_surface_config_new()
        config.platform_tag = GHOSTTY_PLATFORM_MACOS
        config.platform = ghostty_platform_u(macos: ghostty_platform_macos_s(nsview: Unmanaged.passUnretained(self).toOpaque()))
        config.userdata = Unmanaged.passUnretained(self).toOpaque()
        config.scale_factor = Double(NSScreen.main?.backingScaleFactor ?? 2)
        config.context = GHOSTTY_SURFACE_CONTEXT_WINDOW
        surface = command.withCString { command in
            (workingDirectory ?? NSHomeDirectory()).withCString { folder in
                (input ?? "").withCString { input in
                    config.command = command
                    config.working_directory = folder
                    config.initial_input = input
                    return ghostty_surface_new(app, &config)
                }
            }
        }
        let options: NSTrackingArea.Options = [.mouseMoved, .mouseEnteredAndExited, .inVisibleRect, .activeAlways]
        addTrackingArea(NSTrackingArea(rect: .zero, options: options, owner: self))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    deinit {
        if let surface { ghostty_surface_free(surface) }
    }

    static func from(_ userdata: UnsafeMutableRawPointer?) -> TerminalSurfaceView? {
        userdata.map { Unmanaged<TerminalSurfaceView>.fromOpaque($0).takeUnretainedValue() }
    }

    /// Types `text` like a paste: the shell gets no Return, so the user can check the text first.
    func type(_ text: String) {
        guard let surface else { return }
        text.withCString { ghostty_surface_text(surface, $0, UInt(text.utf8.count)) }
    }

    /// Ends the command, for example when the container stops.
    func close() {
        onClose = nil
        if let surface { ghostty_surface_free(surface) }
        surface = nil
    }

    // MARK: Size and focus

    override var acceptsFirstResponder: Bool { true }

    /// A notification or a bell, for example when Claude Code asks a question. It counts only when the user does not look.
    func askForAttention() {
        guard window?.firstResponder !== self || !NSApp.isActive else { return }
        onAttention?(true)
    }

    override func becomeFirstResponder() -> Bool {
        onAttention?(false)
        if let surface { ghostty_surface_set_focus(surface, true) }
        return super.becomeFirstResponder()
    }

    override func resignFirstResponder() -> Bool {
        if let surface { ghostty_surface_set_focus(surface, false) }
        return super.resignFirstResponder()
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        updateSurfaceSize()
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        if let window {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            layer?.contentsScale = window.backingScaleFactor
            CATransaction.commit()
        }
        guard let surface, frame.width > 0, frame.height > 0 else { return }
        let backing = convertToBacking(frame)
        ghostty_surface_set_content_scale(surface, backing.width / frame.width, backing.height / frame.height)
        updateSurfaceSize()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if focusWhenAttached, let window {
            focusWhenAttached = false
            DispatchQueue.main.async { window.makeFirstResponder(self) }
        }
        guard let surface else { return }
        ghostty_surface_set_occlusion(surface, window != nil)
        if window != nil { viewDidChangeBackingProperties() }
    }

    private func updateSurfaceSize() {
        guard let surface else { return }
        let size = convertToBacking(bounds.size)
        ghostty_surface_set_size(surface, UInt32(max(size.width, 1)), UInt32(max(size.height, 1)))
    }

    // MARK: Keyboard

    override func keyDown(with event: NSEvent) {
        guard surface != nil else { return }
        let action = event.isARepeat ? GHOSTTY_ACTION_REPEAT : GHOSTTY_ACTION_PRESS
        let hadMarkedText = markedText.length > 0
        keyText = []
        defer { keyText = nil }
        interpretKeyEvents([event])
        syncPreedit()

        if let texts = keyText, !texts.isEmpty {
            for text in texts { sendKey(action, event: event, text: text) }
        } else {
            sendKey(action, event: event, text: Self.terminalCharacters(of: event),
                    composing: markedText.length > 0 || hadMarkedText)
        }
    }

    override func keyUp(with event: NSEvent) {
        sendKey(GHOSTTY_ACTION_RELEASE, event: event, text: nil)
    }

    override func flagsChanged(with event: NSEvent) {
        let flag: NSEvent.ModifierFlags? = switch event.keyCode {
        case 0x38, 0x3C: .shift
        case 0x3B, 0x3E: .control
        case 0x3A, 0x3D: .option
        case 0x37, 0x36: .command
        case 0x39: .capsLock
        default: nil
        }
        guard let flag else { return }
        sendKey(event.modifierFlags.contains(flag) ? GHOSTTY_ACTION_PRESS : GHOSTTY_ACTION_RELEASE, event: event, text: nil)
    }

    /// Command shortcuts that Ghostty binds, for example ⌘K, go to the terminal. Others go to the app menu.
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard event.type == .keyDown, window?.firstResponder === self, let surface,
              event.modifierFlags.contains(.command) else { return false }
        if let onCloseRequest, event.charactersIgnoringModifiers == "w",
           event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command {
            // After this event, because the close removes this view.
            DispatchQueue.main.async(execute: onCloseRequest)
            return true
        }
        var key = Self.keyEvent(GHOSTTY_ACTION_PRESS, event: event)
        var flags = ghostty_binding_flags_e(0)
        let isBinding = (event.charactersIgnoringModifiers ?? "").withCString { text in
            key.text = text
            return ghostty_surface_key_is_binding(surface, key, &flags)
        }
        // The app keeps quit, hide, minimize, settings and window shortcuts, the New and Split Terminal commands,
        // ⌘1 to ⌘5 and Open Quickly.
        guard isBinding, !["q", "h", "m", ",", "w", "t", "T", "d", "D", "1", "2", "3", "4", "5", "g"].contains(event.charactersIgnoringModifiers ?? "") else { return false }
        keyDown(with: event)
        return true
    }

    @objc func copy(_ sender: Any?) { performBinding("copy_to_clipboard") }
    @objc func paste(_ sender: Any?) { performBinding("paste_from_clipboard") }
    @objc override func selectAll(_ sender: Any?) { performBinding("select_all") }

    private func performBinding(_ action: String) {
        guard let surface else { return }
        _ = ghostty_surface_binding_action(surface, action, UInt(action.utf8.count))
    }

    private func sendKey(_ action: ghostty_input_action_e, event: NSEvent, text: String?, composing: Bool = false) {
        guard let surface else { return }
        var key = Self.keyEvent(action, event: event)
        key.composing = composing
        // Control characters are encoded by Ghostty itself.
        if let text, let first = text.utf8.first, first >= 0x20 {
            text.withCString { pointer in
                key.text = pointer
                _ = ghostty_surface_key(surface, key)
            }
        } else {
            _ = ghostty_surface_key(surface, key)
        }
    }

    private static func keyEvent(_ action: ghostty_input_action_e, event: NSEvent) -> ghostty_input_key_s {
        var key = ghostty_input_key_s()
        key.action = action
        key.keycode = UInt32(event.keyCode)
        key.mods = mods(event.modifierFlags)
        // Control and command do not change the text of a key; the other modifiers can.
        key.consumed_mods = mods(event.modifierFlags.subtracting([.control, .command]))
        if event.type == .keyDown || event.type == .keyUp,
           let scalar = event.characters(byApplyingModifiers: [])?.unicodeScalars.first {
            key.unshifted_codepoint = scalar.value
        }
        return key
    }

    static func mods(_ flags: NSEvent.ModifierFlags) -> ghostty_input_mods_e {
        var mods = GHOSTTY_MODS_NONE.rawValue
        if flags.contains(.shift) { mods |= GHOSTTY_MODS_SHIFT.rawValue }
        if flags.contains(.control) { mods |= GHOSTTY_MODS_CTRL.rawValue }
        if flags.contains(.option) { mods |= GHOSTTY_MODS_ALT.rawValue }
        if flags.contains(.command) { mods |= GHOSTTY_MODS_SUPER.rawValue }
        if flags.contains(.capsLock) { mods |= GHOSTTY_MODS_CAPS.rawValue }
        return ghostty_input_mods_e(mods)
    }

    /// The text of a key without control characters and without the private codes of function keys.
    private static func terminalCharacters(of event: NSEvent) -> String? {
        guard let characters = event.characters, let scalar = characters.unicodeScalars.first else { return nil }
        if characters.unicodeScalars.count == 1 {
            if scalar.value < 0x20 { return event.characters(byApplyingModifiers: event.modifierFlags.subtracting(.control)) }
            if (0xF700...0xF8FF).contains(scalar.value) { return nil }
        }
        return characters
    }

    private func syncPreedit() {
        guard let surface else { return }
        let text = markedText.string
        if text.isEmpty {
            ghostty_surface_preedit(surface, nil, 0)
        } else {
            text.withCString { ghostty_surface_preedit(surface, $0, UInt(text.utf8.count)) }
        }
    }

    // MARK: NSTextInputClient

    func insertText(_ string: Any, replacementRange: NSRange) {
        let text = (string as? NSAttributedString)?.string ?? (string as? String) ?? ""
        markedText = NSMutableAttributedString()
        if keyText != nil {
            keyText?.append(text)
        } else if let surface {
            // Text from outside a key press, for example from the emoji picker.
            text.withCString { ghostty_surface_text(surface, $0, UInt(text.utf8.count)) }
        }
    }

    func setMarkedText(_ string: Any, selectedRange: NSRange, replacementRange: NSRange) {
        markedText = NSMutableAttributedString(string: (string as? NSAttributedString)?.string ?? (string as? String) ?? "")
        if keyText == nil { syncPreedit() }
    }

    func unmarkText() {
        markedText = NSMutableAttributedString()
        if keyText == nil { syncPreedit() }
    }

    // Keys like Return and the arrows come here; keyDown sends them to the terminal.
    override func doCommand(by selector: Selector) {}

    func selectedRange() -> NSRange { NSRange(location: NSNotFound, length: 0) }
    func markedRange() -> NSRange { markedText.length > 0 ? NSRange(location: 0, length: markedText.length) : NSRange(location: NSNotFound, length: 0) }
    func hasMarkedText() -> Bool { markedText.length > 0 }
    func attributedSubstring(forProposedRange range: NSRange, actualRange: NSRangePointer?) -> NSAttributedString? { nil }
    func validAttributesForMarkedText() -> [NSAttributedString.Key] { [] }
    func characterIndex(for point: NSPoint) -> Int { 0 }

    /// Where the input method shows its window: at the cursor.
    func firstRect(forCharacterRange range: NSRange, actualRange: NSRangePointer?) -> NSRect {
        guard let surface, let window else { return .zero }
        var x = 0.0, y = 0.0, width = 0.0, height = 0.0
        ghostty_surface_ime_point(surface, &x, &y, &width, &height)
        let rect = NSRect(x: x, y: frame.height - y, width: width, height: max(height, 1))
        return window.convertToScreen(convert(rect, to: nil))
    }
}
