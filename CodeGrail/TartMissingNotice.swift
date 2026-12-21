import SwiftUI
import WorkspaceCore

/// What to do when Tart is missing. The Sandbox card of a project and of a folder, and the page in place of VS Code, show the same text and buttons.
struct TartMissingNotice: View {
    @Environment(\.theme) private var theme

    static let text = "A macOS VM runs with Tart, and Tart is not installed on this Mac. Install it with Homebrew, then click Check Again. Or select Container."

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(Self.text, systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(theme.danger)
                .fixedSize(horizontal: false, vertical: true)
            HStack { Actions() }
        }
    }

    /// Install, the website, a new check that starts the VMs that waited for Tart, and help.
    struct Actions: View {
        @Environment(AppModel.self) private var model

        var body: some View {
            Button("Install with Homebrew") { model.runInWorkspaceTerminal(TartVM.installCommand, name: "Install Tart") }
                .buttonStyle(.borderedProminent)
                .help("Run the install in the terminal of the workspace")
            Link("Tart Website", destination: TartVM.website)
            Button("Check Again", systemImage: "arrow.clockwise") { Task { await model.checkToolsAgain() } }
            Button("Ask Claude…") { model.askClaude(problem: "Tart is not installed, so a macOS VM cannot start.") }
        }
    }
}
