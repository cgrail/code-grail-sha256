import Foundation

/// The application firewall of macOS. The firewall of a VM is a proxy in the app on the Mac, so the VM must be able
/// to connect to the app. When the firewall of the Mac blocks incoming connections to the app, the VM cannot reach the internet.
public enum MacFirewall {
    static let tool = "/usr/libexec/ApplicationFirewall/socketfilterfw"

    /// `true` when the firewall of the Mac blocks incoming connections to the app at `appPath`:
    /// all incoming connections (state 2), or the ones of this app (state 1).
    public static func blocksIncoming(appPath: String, runner: CommandRunner) async -> Bool {
        switch await state(runner: runner) {
        case 2: return true
        case 1:
            let answer = (try? await runner.run(tool, ["--getappblocked", appPath]))?.output ?? ""
            return answer.contains("is blocked")
        default: return false
        }
    }

    /// 0: off, 1: on, 2: blocks all incoming connections. `nil` when the tool gives no state.
    static func state(runner: CommandRunner) async -> Int? {
        let answer = (try? await runner.run(tool, ["--getglobalstate"]))?.output ?? ""
        guard let range = answer.range(of: "State = ") else { return nil }
        return Int(answer[range.upperBound...].prefix { $0.isNumber })
    }

    /// A command line for the terminal that lets the app at `appPath` get incoming connections.
    /// It turns off **Block all incoming connections**, because that setting blocks each app. It asks for the password of the user.
    public static func allowCommand(appPath: String) -> String {
        "sudo " + TerminalCommand.line([tool, "--setblockall", "off", "--add", appPath, "--unblockapp", appPath])
    }

    /// The firewall in **System Settings**.
    public static let settingsURL = URL(string: "x-apple.systempreferences:com.apple.Network-Settings.extension?Firewall")!
}
