import Foundation

/// The shells of the app report each command that succeeds, so that the app can show the commands that a folder uses most.
/// A shell sends the command as the title of the terminal, after `mark`. The title of Ghostty holds at most 255 bytes,
/// so longer commands and commands with control characters stay out.
extension TerminalCommand {
    static let mark = "code-grail-command:"

    /// The command of a title that a shell of the app sent, or `nil` for another title.
    public static func reportedCommand(title: String) -> String? {
        title.hasPrefix(mark) ? String(title.dropFirst(mark.count)) : nil
    }

    /// For the init command of fish. `$status` is the status of the command in the first line of the handler.
    public static let fishCommandReport = "function __grail_command --on-event fish_postexec; "
        + "test $status -eq 0; and test (string length -- \"$argv[1]\") -le 200; "
        + "and not string match -qr '[[:cntrl:]]' -- \"$argv[1]\"; and printf '\\e]2;\(mark)%s\\a' \"$argv[1]\"; end"

    /// The init command of fish in the terminals of the app: the prompt marks and the command report.
    static let fishInit = fishPromptMarksBefore4 + "; " + fishCommandReport

    /// For the `.zshrc` of zsh, like in the VM. `precmd` gets the status of the command that `preexec` saw.
    public static let zshCommandReport = "__grail_preexec() { __grail_command=$1; }; "
        + "__grail_precmd() { local s=$?; [ $s -eq 0 ] && [ -n \"$__grail_command\" ] && [ ${#__grail_command} -le 200 ] "
        + "&& [[ $__grail_command != *[[:cntrl:]]* ]] && printf '\\e]2;\(mark)%s\\a' \"$__grail_command\"; __grail_command=; }; "
        + "autoload -Uz add-zsh-hook; add-zsh-hook preexec __grail_preexec; add-zsh-hook precmd __grail_precmd"
}
