import SwiftUI
import WorkspaceCore

/// What to do when the firewall of the Mac blocks the app, so a VM with its firewall cannot reach the internet.
/// The Sandbox card and the page in place of VS Code show the same text and buttons.
struct MacFirewallNotice: View {
    @Environment(\.theme) private var theme
    let projectPath: String

    static let text = "The firewall of your Mac blocks incoming connections to Code Grail. The VM reaches the internet only through the proxy of Code Grail on your Mac, so it cannot download VS Code. Allow Code Grail in the firewall of the Mac, or turn off the firewall of the VMs."

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(Self.text, systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(theme.danger)
                .fixedSize(horizontal: false, vertical: true)
            HStack { Actions(projectPath: projectPath) }
        }
    }

    /// Allow the app with sudo in the terminal, the settings, the VM without its firewall, and a new start.
    struct Actions: View {
        @Environment(AppModel.self) private var model
        let projectPath: String

        var body: some View {
            Button("Allow in the Terminal") {
                model.runInWorkspaceTerminal(MacFirewall.allowCommand(appPath: Bundle.main.bundlePath), name: "Firewall")
            }
            .buttonStyle(.borderedProminent)
            .help("Turn off Block all incoming connections and allow Code Grail. The terminal asks for your password.")
            Link("Firewall Settings", destination: MacFirewall.settingsURL)
            Button("Turn Off the VM Firewall") { model.setVMFirewall(false, projectPath: projectPath) }
                .help("The VMs of the project can then reach any host.")
            Button("Try Again", systemImage: "arrow.clockwise") { model.retryMacFirewall() }
        }
    }
}
