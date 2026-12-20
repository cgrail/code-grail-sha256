import Foundation

/// The commands that the terminal of the app runs, as one line for `/bin/sh -c`.
public enum TerminalCommand {
    /// The shell of the container user `dev`, in the folder of `target`.
    public static func containerShell(for target: EditorTarget) -> String {
        line(["/usr/bin/env", "PATH=\(HostSearchPath.value)", "container", "exec",
              "--interactive", "--tty", "--user", "dev", "--workdir", target.path,
              // The same variables as the editor, so that Claude Code finds its sign-in.
              "--env", "HOME=/home/dev", "--env", "CLAUDE_CONFIG_DIR=/data/claude", "--env", "DISABLE_AUTOUPDATER=1",
              // The container has no terminfo for Ghostty.
              "--env", "TERM=xterm-256color", "--env", "COLORTERM=truecolor",
              ContainerSpec.containerName(for: target),
              // The editor token stays with the editor.
              "env", "-u", "WW_TOKEN", "fish", "--login"])
    }

    /// The shell of `profile`, in the folder of `target`.
    public static func shell(_ profile: TerminalProfile, for target: EditorTarget) -> String {
        switch profile {
        case .container: containerShell(for: target)
        case .mac(let shell): macShell(shell)
        }
    }

    /// The login shell `shell` of the user on the Mac. The app starts it in the folder of the worktree.
    /// The git options of `HostGit` apply to each git command in it, also to the git calls of a prompt.
    public static func macShell(_ shell: String) -> String {
        line(["/usr/bin/env"] + HostGit.environment
             // The Mac has no terminfo for Ghostty.
             + ["TERM=xterm-256color", "COLORTERM=truecolor", shell, "-l"])
    }

    /// Shows a log file from its start and follows the new lines.
    public static func followLog(path: String) -> String {
        line(["/usr/bin/tail", "-n", "+1", "-F", path])
    }

    /// Installs Git LFS on the Mac with Homebrew, then checks out the files of a clone that failed without it.
    /// One command, because Ghostty runs it after `exec`.
    public static func installGitLFS(checkingOut clonePath: String) -> String {
        onMac(line(["brew", "install", "git-lfs"]) + " && " + line(["cd", clonePath])
              + " && " + line(["git", "restore", "--source=HEAD", ":/"]))
    }

    /// Runs `script` in `/bin/sh` on the Mac, with the search path of `HostSearchPath`.
    /// One command, because Ghostty runs it after `exec`.
    public static func onMac(_ script: String) -> String {
        line(["/bin/sh", "-c", "PATH=\(quoted(HostSearchPath.value)); export PATH; " + script])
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
