import Foundation

/// The shells of the app report each command that succeeds, so that the app can show the commands that a folder uses most.
/// A command that the user stops with Ctrl-C (status 130) counts too, because a server like `npm start` ends only so.
/// A shell sends the command as the title of the terminal, after `mark`. The title of Ghostty holds at most 255 bytes,
/// so longer commands and commands with control characters stay out.
extension TerminalCommand {
    /// The mark of a command in the root of the folder: `code-grail-command:npm start`.
    static let mark = "code-grail-command:"
    /// The mark of a command in a subfolder: `code-grail-command-in:ui//npm start`. A relative path has no `//`.
    static let markIn = "code-grail-command-in:"

    /// The command of a title that a shell of the app sent, as the line that `FolderCommands` saves, or `nil` for another title.
    public static func reportedCommand(title: String) -> String? {
        if title.hasPrefix(mark) { return String(title.dropFirst(mark.count)) }
        guard title.hasPrefix(markIn), let split = title.range(of: "//", range: title.index(title.startIndex, offsetBy: markIn.count)..<title.endIndex)
        else { return nil }
        return FolderCommand(folder: String(title[title.index(title.startIndex, offsetBy: markIn.count)..<split.lowerBound]),
                             command: String(title[split.upperBound...])).line
    }

    /// For the init command of fish. Each shell starts in the root of the folder and keeps it in `__grail_root`.
    /// A command in a subfolder reports the subfolder too. A command outside the folder is not reported.
    /// `$status` is the status of the command in the first line of the handler.
    public static let fishCommandReport = "set -g __grail_root $PWD; function __grail_command --on-event fish_postexec; "
        + "test $status -eq 0 -o $status -eq 130; or return; set -l d; "
        + "if test \"$PWD\" != \"$__grail_root\"; string match -q -- \"$__grail_root/*\" \"$PWD\"; or return; "
        + "set d (string sub -s (math (string length -- \"$__grail_root\") + 2) -- \"$PWD\"); end; "
        + "test (string length -- \"$d$argv[1]\") -le 200; or return; string match -qr '[[:cntrl:]]' -- \"$d$argv[1]\"; and return; "
        + "if test -z \"$d\"; printf '\\e]2;\(mark)%s\\a' \"$argv[1]\"; "
        + "else; printf '\\e]2;\(markIn)%s//%s\\a' \"$d\" \"$argv[1]\"; end; end"

    /// The end of `precmd` in zsh and bash, with the status in `s` and the command in `c`, like `fishCommandReport`.
    /// It returns the status, so that a prompt after it still shows the status of the command.
    static let shellReport = #"[ $s -eq 0 -o $s -eq 130 ] && [ -n "$c" ] || return $s; "#
        + #"if [[ $PWD != "$__grail_root" ]]; then [[ $PWD == "$__grail_root"/* ]] || return $s; d=${PWD#"$__grail_root"/}; fi; "#
        + #"[ $(( ${#d} + ${#c} )) -le 200 ] && [[ $d$c != *[[:cntrl:]]* ]] || return $s; "#
        + #"if [ -z "$d" ]; then printf '\e]2;\#(mark)%s\a' "$c"; else printf '\e]2;\#(markIn)%s//%s\a' "$d" "$c"; fi; return $s"#

    /// The init command of fish in the terminals of the app: the prompt marks and the command report.
    static let fishInit = fishPromptMarksBefore4 + "; " + fishCommandReport

    /// For the start files of zsh, like `/etc/zshrc` in the VM and `.zshenv` on the Mac.
    /// `precmd` gets the status of the command that `preexec` saw.
    public static let zshCommandReport = "__grail_root=$PWD; __grail_preexec() { __grail_command=$1; }; "
        + "__grail_precmd() { local s=$? c=$__grail_command d=; __grail_command=; " + shellReport + "; }; "
        + "autoload -Uz add-zsh-hook; add-zsh-hook preexec __grail_preexec; add-zsh-hook precmd __grail_precmd"

    /// For the start file of bash. Bash on the Mac has no `preexec`, so `precmd` reads the last line of the history.
    /// shortcut: a command that does not go into the history, like a repeat with `HISTCONTROL=ignoredups`, stays out.
    static let bashCommandReport = #"__grail_history() { local h; h=$(HISTTIMEFORMAT= builtin history 1); "#
        + #"h=${h#"${h%%[![:space:]]*}"}; __grail_number=${h%%[!0-9]*}; __grail_command=${h#*[0-9]  }; }; "#
        + #"__grail_precmd() { local s=$? n=$__grail_number c= d=; __grail_history; [ "$__grail_number" != "$n" ] || return $s; "#
        + #"c=$__grail_command; "# + shellReport + "; }; "
        + #"__grail_root=$PWD; __grail_history; PROMPT_COMMAND="__grail_precmd${PROMPT_COMMAND:+; $PROMPT_COMMAND}""#

    /// `ZDOTDIR` of zsh on the Mac. zsh reads `.zshenv` from it, which gives zsh back the folder of the user.
    /// Then zsh reads the other start files of the user.
    static let zshEnv = "if [[ -n ${GRAIL_ZDOTDIR+x} ]]; then ZDOTDIR=$GRAIL_ZDOTDIR; unset GRAIL_ZDOTDIR; else unset ZDOTDIR; fi\n"
        + "[[ -r ${ZDOTDIR:-$HOME}/.zshenv ]] && source ${ZDOTDIR:-$HOME}/.zshenv\n" + zshCommandReport + "\n"

    /// The `--rcfile` of bash on the Mac. Bash reads no `--rcfile` as a login shell, so the file reads the start files
    /// of a login shell itself.
    static let bashRC = "[ -r /etc/profile ] && . /etc/profile\n"
        + "for f in ~/.bash_profile ~/.bash_login ~/.profile; do [ -r \"$f\" ] && { . \"$f\"; break; }; done; unset f\n"
        + bashCommandReport + "\n"

    /// The folder of the start files of zsh and bash on the Mac.
    public static var shellFolder: URL { AppFolders.applicationSupport.appendingPathComponent("shell") }

    /// Writes the start files that make zsh and bash on the Mac report commands. `macShell` gives them to the shells.
    public static func writeShellFiles(to folder: URL = shellFolder) throws {
        try FileManager.default.createDirectory(at: folder.appendingPathComponent("zsh"), withIntermediateDirectories: true)
        try zshEnv.write(to: folder.appendingPathComponent("zsh/.zshenv"), atomically: true, encoding: .utf8)
        try bashRC.write(to: folder.appendingPathComponent("bashrc"), atomically: true, encoding: .utf8)
    }
}
