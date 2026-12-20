import Foundation

/// Goes to the last Claude Code tab of a VS Code page: the app sends `ImageFiles.claudeKey` to the page.
/// The key works only after VS Code loaded the extensions, so the app tries again each second until a Claude panel shows.
public enum EditorClaude {
    public enum Step: Equatable {
        /// Send the key, then check again.
        case send
        /// VS Code is not loaded yet: check again.
        case wait
        /// A Claude panel shows, or the tries are used up.
        case stop
    }

    /// The state of the page: 2 when a Claude Code panel shows, 1 when VS Code is loaded, else 0.
    /// The panels of an extension are frames with the ID of the extension in their address.
    public static let stateScript = """
    document.querySelector('iframe[src*="extensionId=anthropic.claude-code"]') ? 2 : document.querySelector('.monaco-workbench') ? 1 : 0
    """

    /// The keys to send to a loaded VS Code.
    public static let tries = 20

    /// The next step for the result of `stateScript`. `sent` is `true` when the app sent the key before.
    /// A panel that shows before the first key can be a hidden tab, so the key goes out at least once.
    public static func step(state: Int?, sent: Bool, triesLeft: Int) -> Step {
        guard let state, state > 0 else { return .wait }
        if state == 2 && sent { return .stop }
        return triesLeft > 0 ? .send : .stop
    }
}
