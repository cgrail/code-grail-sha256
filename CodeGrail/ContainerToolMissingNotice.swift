import SwiftUI
import WorkspaceCore

/// What to do when the container tool is missing. The Sandbox card of a project and of a folder, and the page in place of VS Code, show the same text and buttons.
struct ContainerToolMissingNotice: View {
    @Environment(\.theme) private var theme

    static let text = "A container runs with Apple's container tool, and it is not installed on this Mac. Install its signed package, then click Check Again. Or select Mac."

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(Self.text, systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(theme.danger)
                .fixedSize(horizontal: false, vertical: true)
            HStack { Actions() }
        }
    }

    /// The download, a new check that starts the containers that waited for the tool, and help.
    struct Actions: View {
        @Environment(AppModel.self) private var model

        var body: some View {
            Link("Download the Container Tool", destination: ContainerManager.downloadURL)
                .buttonStyle(.borderedProminent)
            Button("Check Again", systemImage: "arrow.clockwise") { Task { await model.checkToolsAgain() } }
            Button("Ask Claude…") { model.askClaude(problem: "Apple's container tool is not installed, so a container cannot start.") }
        }
    }
}
