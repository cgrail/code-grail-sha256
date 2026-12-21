import Foundation

/// Claude Code in VS Code tells the app when it waits for the user or is done with a task.
/// Hooks in the managed settings of Claude Code write a marker file in the container or VM, and the app reads it.
/// The terminal has its own bell, so Claude Code in the terminal writes no marker.
public enum EditorAttention {
    static let markerPath = "/tmp/code-grail-attention"
    /// Claude Code sets `CLAUDE_CODE_ENTRYPOINT` to `cli` in the terminal.
    static let hookCommand = "[ \"$CLAUDE_CODE_ENTRYPOINT\" = cli ] || date +%s > \(markerPath)"

    /// The managed settings of Claude Code: `Notification` when Claude needs the user, `Stop` when it is done.
    /// Claude Code adds these hooks to the hooks of the user. The container has them in `/etc/claude-code`.
    public static let managedSettings: String = {
        let hook: [[String: Any]] = [["hooks": [["type": "command", "command": hookCommand]]]]
        let json: [String: Any] = ["hooks": ["Notification": hook, "Stop": hook]]
        let data = try! JSONSerialization.data(withJSONObject: json, options: [.sortedKeys, .withoutEscapingSlashes])
        return String(decoding: data, as: UTF8.self) + "\n"
    }()

    /// The place of the managed settings in a macOS VM.
    static let vmSettingsFolder = "/Library/Application Support/ClaudeCode"

    /// Prints the marker and removes it, so that each marker counts once.
    static let readScript = "cat \(markerPath) 2> /dev/null && rm -f \(markerPath)"

    /// `true` when Claude Code in VS Code of the container `name` waited for the user since the last check.
    public static func check(container name: String, runner: CommandRunner) async -> Bool {
        await asks(runner, ContainerManager.tool, ["exec", name, "/bin/sh", "-c", readScript])
    }

    /// `true` when Claude Code in VS Code of the VM `name` waited for the user since the last check.
    public static func check(vm name: String, runner: CommandRunner) async -> Bool {
        await asks(runner, TartVM.tool, ["exec", name, "/bin/sh", "-c", readScript])
    }

    private static func asks(_ runner: CommandRunner, _ tool: String, _ arguments: [String]) async -> Bool {
        guard let result = try? await runner.run(tool, arguments), result.succeeded else { return false }
        return !result.output.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}
