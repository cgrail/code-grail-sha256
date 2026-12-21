import Foundation

/// The commands that the terminal of the app runs, as one line for `/bin/sh -c`.
public enum TerminalCommand {
    /// The shell of the container user `dev`, in the folder of `target`.
    public static func containerShell(for target: EditorTarget) -> String {
        line(["/usr/bin/env", "PATH=\(HostSearchPath.value)", "container", "exec",
              "--interactive", "--tty", "--user", "dev", "--workdir", target.path,
              // The same variables as the editor, so that Claude Code finds its sign-in.
              "--env", "HOME=/home/dev", "--env", "CLAUDE_CONFIG_DIR=/data/claude", "--env", "DISABLE_AUTOUPDATER=1",
              // The container has no terminfo for Ghostty. TERM_PROGRAM tells Claude Code that the terminal shows notifications.
              "--env", "TERM=xterm-256color", "--env", "COLORTERM=truecolor", "--env", "TERM_PROGRAM=ghostty",
              ContainerSpec.containerName(for: target),
              // The editor token stays with the editor.
              "env", "-u", "WW_TOKEN", "fish", "--login", "--init-command", fishInit])
    }

    /// The login shell of the VM user, in the folder of `target`. The folder has the same path as on the Mac.
    public static func vmShell(for target: EditorTarget) -> String {
        line(["/usr/bin/env", "PATH=\(HostSearchPath.value)", TartVM.tool, "exec", "-i", "-t", TartVM.name(for: target),
              "sudo", "-u", TartVM.user, "-H", "/usr/bin/env", "TERM=xterm-256color", "COLORTERM=truecolor", "TERM_PROGRAM=ghostty",
              "/bin/sh", "-c", #"cd "$1" && exec /bin/zsh -l"#, "sh", target.path])
    }

    /// `fishPromptMarks` for fish before version 4, like fish 3.6 in the container. Fish 4 sends the marks itself.
    public static let fishPromptMarksBefore4 = "if test (string split . -- $version)[1] -lt 4; \(fishPromptMarks); end"

    /// Marks the prompt and the command output of fish with OSC 133, like the shell integration of Ghostty.
    /// With the marks, Ghostty clears the prompt on a resize and fish draws it again. Without them,
    /// each resize leaves a copy of the prompt.
    public static let fishPromptMarks = "function __grail_prompt_start --on-event fish_prompt; printf '\\e]133;A\\a'; end; "
        + "function __grail_output_start --on-event fish_preexec; printf '\\e]133;C\\a'; end; "
        + "function __grail_output_end --on-event fish_postexec; printf '\\e]133;D;%s\\a' $status; end"

    /// The shell of `profile`, in the folder of `target`.
    public static func shell(_ profile: TerminalProfile, for target: EditorTarget) -> String {
        switch profile {
        case .container: containerShell(for: target)
        case .vm: vmShell(for: target)
        case .mac(let shell): macShell(shell)
        }
    }

    /// The login shell `shell` of the user on the Mac. The app starts it in the folder of the worktree.
    /// The git options of `HostGit` apply to each git command in it, also to the git calls of a prompt.
    /// fish, zsh and bash report the commands that succeed. zsh and bash get the files of `writeShellFiles` in `folder`.
    public static func macShell(_ shell: String, folder: URL = shellFolder,
                                zdotdir: String? = ProcessInfo.processInfo.environment["ZDOTDIR"]) -> String {
        let zshEnv = folder.appendingPathComponent("zsh/.zshenv"), bashRC = folder.appendingPathComponent("bashrc")
        // Without its start file, zsh would read no start files of the user.
        let has = { (file: URL) in FileManager.default.fileExists(atPath: file.path) }
        let start: [String] = switch (shell as NSString).lastPathComponent {
        case "fish": [shell, "-l", "--init-command", fishInit]
        case "zsh" where has(zshEnv):
            ["ZDOTDIR=" + zshEnv.deletingLastPathComponent().path] + (zdotdir.map { ["GRAIL_ZDOTDIR=" + $0] } ?? []) + [shell, "-l"]
        case "bash" where has(bashRC): [shell, "--rcfile", bashRC.path]
        default: [shell, "-l"]
        }
        // The Mac has no terminfo for Ghostty.
        return line(["/usr/bin/env"] + HostGit.environment + ["TERM=xterm-256color", "COLORTERM=truecolor"] + start)
    }

    /// Shows a log file from its start and follows the new lines.
    public static func followLog(path: String) -> String {
        line(["/usr/bin/tail", "-n", "+1", "-F", path])
    }

    /// Installs Git LFS on the Mac with Homebrew, then checks out the files of a clone that failed without it.
    /// Like each command for a command terminal, the terminal types it into the login shell of the user.
    /// So it goes into the history of the shell, and the shell stays when it ends. It works in zsh, bash and fish.
    public static func installGitLFS(checkingOut clonePath: String) -> String {
        line(["brew", "install", "git-lfs"]) + " && " + line(["cd", clonePath])
            + " && " + line(["git", "restore", "--source=HEAD", ":/"])
    }

    /// Joins `words` into one line for `/bin/sh -c`. Words with other characters than letters,
    /// digits and `/._-=:` get single quotes.
    public static func line(_ words: [String]) -> String {
        words.map(quoted).joined(separator: " ")
    }

    static func quoted(_ word: String) -> String {
        let plain = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "/._-=:"))
        if !word.isEmpty && word.unicodeScalars.allSatisfy({ plain.contains($0) && $0.isASCII }) { return word }
        return "'" + word.replacingOccurrences(of: "'", with: #"'\''"#) + "'"
    }
}
