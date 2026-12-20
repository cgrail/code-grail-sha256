import Foundation

/// Puts the keyboard focus in the Claude Code chat of a VS Code page: the app sends `ImageFiles.claudeKey` to the page.
/// The key works only after VS Code loaded the extensions, so the app tries again each second until the chat has the focus.
public enum EditorClaude {
    public enum Step: Equatable {
        /// Send the key, then check again.
        case send
        /// VS Code is not loaded yet: check again.
        case wait
        /// The Claude chat has the keyboard focus, or the tries are used up.
        case stop
    }

    /// The state of the page: 2 when a Claude Code chat has the keyboard focus, 1 when VS Code is loaded, else 0.
    /// The panels of an extension are frames with the ID of the extension in their address, like `extensionId=Anthropic.claude-code`.
    public static let stateScript = """
    /extensionId=anthropic\\.claude-code/i.test(document.activeElement?.src || '') ? 2 : document.querySelector('.monaco-workbench') ? 1 : 0
    """

    /// The keys to send to a loaded VS Code.
    public static let tries = 20

    /// The next step for the result of `stateScript`.
    public static func step(state: Int?, triesLeft: Int) -> Step {
        guard let state, state > 0 else { return .wait }
        return state == 2 || triesLeft == 0 ? .stop : .send
    }
}
