import AppKit
import GhosttyKit
import WorkspaceCore

/// The one libghostty app of the process. Each `TerminalSurfaceView` makes its surface with it.
/// libghostty calls the callbacks below from any thread; they move to the main thread.
@MainActor
final class GhosttyRuntime {
    static let shared = GhosttyRuntime()

    private(set) var app: ghostty_app_t?
    /// The colors of `AppAppearance.terminalColors` that the terminals have. `nil`: the colors of the user.
    private var colors: String?

    private init() {
        guard ghostty_init(UInt(CommandLine.argc), CommandLine.unsafeArgv) == GHOSTTY_SUCCESS,
              let config = Self.config(colors: nil) else { return }

        var runtime = ghostty_runtime_config_s(
            userdata: nil,
            supports_selection_clipboard: false,
            wakeup_cb: { _ in
                DispatchQueue.main.async { MainActor.assumeIsolated { GhosttyRuntime.shared.tick() } }
            },
            // The app has no windows, tabs or splits of Ghostty. It handles only the commands that its shells report
            // in the title, the notifications and bells that ask for attention, like a question of Claude Code,
            // and the links that the user clicks.
            action_cb: { _, target, action in
                guard target.tag == GHOSTTY_TARGET_SURFACE else { return false }
                let userdata = ghostty_surface_userdata(target.target.surface)
                switch action.tag {
                case GHOSTTY_ACTION_SET_TITLE:
                    guard let title = action.action.set_title.title,
                          let command = TerminalCommand.reportedCommand(title: String(cString: title)) else { return false }
                    DispatchQueue.main.async { MainActor.assumeIsolated { TerminalSurfaceView.from(userdata)?.onCommand?(command) } }
                    return true
                case GHOSTTY_ACTION_OPEN_URL:
                    let value = action.action.open_url
                    guard let url = value.url else { return false }
                    let link = String(decoding: Data(bytes: url, count: Int(value.len)), as: UTF8.self)
                    DispatchQueue.main.async { MainActor.assumeIsolated { TerminalSurfaceView.from(userdata)?.onOpenURL?(link) } }
                    return true
                case GHOSTTY_ACTION_DESKTOP_NOTIFICATION, GHOSTTY_ACTION_RING_BELL:
                    DispatchQueue.main.async { MainActor.assumeIsolated { TerminalSurfaceView.from(userdata)?.askForAttention() } }
                    return true
                default:
                    return false
                }
            },
            read_clipboard_cb: { userdata, location, state, _, _, _ in
                MainActor.assumeIsolated { GhosttyRuntime.readClipboard(userdata, location: location, state: state) }
            },
            confirm_read_clipboard_cb: { userdata, confirm, state, _ in
                let text = confirm.flatMap { GhosttyRuntime.text(of: $0.pointee) } ?? ""
                DispatchQueue.main.async {
                    MainActor.assumeIsolated { GhosttyRuntime.confirmPaste(userdata, text: text, state: state) }
                }
            },
            write_clipboard_cb: { _, location, content, count, _ in
                guard location == GHOSTTY_CLIPBOARD_STANDARD, let content else { return }
                let items = (0..<count).map { content[$0] }
                guard let item = items.first(where: { String(cString: $0.mime) == "text/plain" }),
                      let data = item.data else { return }
                let text = String(decoding: Data(bytes: data, count: item.len), as: UTF8.self)
                DispatchQueue.main.async {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(text, forType: .string)
                }
            },
            close_surface_cb: { userdata, _ in
                DispatchQueue.main.async { MainActor.assumeIsolated { TerminalSurfaceView.from(userdata)?.onClose?() } }
            }
        )
        app = ghostty_app_new(&runtime, config)
        ghostty_config_free(config)
        if let app { ghostty_app_set_focus(app, NSApp.isActive) }
    }

    /// Gives all terminals `colors`, also the open ones.
    func apply(colors: String?) {
        guard let app, colors != self.colors, let config = Self.config(colors: colors) else { return }
        self.colors = colors
        ghostty_app_update_config(app, config)
        ghostty_config_free(config)
    }

    /// The Ghostty settings of the user, for example the font and the theme, then `colors`.
    private static func config(colors: String?) -> ghostty_config_t? {
        guard let config = ghostty_config_new() else { return nil }
        ghostty_config_load_default_files(config)
        ghostty_config_load_recursive_files(config)
        if let colors {
            let file = AppFolders.applicationSupport.appendingPathComponent("terminal-colors.conf")
            if (try? Data(colors.utf8).write(to: file)) != nil { ghostty_config_load_file(config, file.path) }
        }
        ghostty_config_finalize(config)
        return config
    }

    private func tick() {
        if let app { ghostty_app_tick(app) }
    }

    private static func readClipboard(_ userdata: UnsafeMutableRawPointer?, location: ghostty_clipboard_e,
                                      state: UnsafeMutableRawPointer?) -> ghostty_clipboard_read_result_e {
        guard location == GHOSTTY_CLIPBOARD_STANDARD, let surface = TerminalSurfaceView.from(userdata)?.surface else {
            return GHOSTTY_CLIPBOARD_READ_UNSUPPORTED
        }
        guard let text = NSPasteboard.general.string(forType: .string) else { return GHOSTTY_CLIPBOARD_READ_UNAVAILABLE }
        complete(surface, text: text, state: state, confirmed: false)
        return GHOSTTY_CLIPBOARD_READ_STARTED
    }

    /// libghostty asks before it pastes text that can run commands, for example text with a new line.
    private static func confirmPaste(_ userdata: UnsafeMutableRawPointer?, text: String, state: UnsafeMutableRawPointer?) {
        guard let surface = TerminalSurfaceView.from(userdata)?.surface else { return }
        let alert = NSAlert()
        alert.messageText = "Paste This Text?"
        alert.informativeText = "The text can run commands in the terminal:\n\n" + String(text.prefix(500))
        alert.addButton(withTitle: "Paste")
        alert.addButton(withTitle: "Cancel")
        if alert.runModal() == .alertFirstButtonReturn {
            complete(surface, text: text, state: state, confirmed: true)
        } else {
            ghostty_surface_deny_clipboard_request(surface, state)
        }
    }

    private static func complete(_ surface: ghostty_surface_t, text: String, state: UnsafeMutableRawPointer?,
                                 confirmed: Bool) {
        "text/plain".withCString { mime in
            text.withCString { data in
                var content = ghostty_clipboard_content_s(mime: mime, data: data, len: strlen(data))
                withUnsafePointer(to: &content) { contents in
                    var request = ghostty_clipboard_complete_s(contents: contents, contents_len: 1, available: nil,
                                                               available_len: 0, confirmed: confirmed, remember: false)
                    ghostty_surface_complete_clipboard_request(surface, &request, state)
                }
            }
        }
    }

    /// The plain text of a paste that libghostty wants to confirm.
    nonisolated private static func text(of confirm: ghostty_clipboard_confirm_s) -> String? {
        guard let contents = confirm.contents else { return nil }
        for index in 0..<confirm.contents_len where String(cString: contents[index].mime) == "text/plain" {
            guard let data = contents[index].data else { return "" }
            return String(decoding: Data(bytes: data, count: contents[index].len), as: UTF8.self)
        }
        return nil
    }
}
