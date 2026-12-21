import SwiftUI
import WorkspaceCore

/// Bars at the top of the content, in place of alerts: the last error, the clone of a link, and the question for the default view.
struct NoticeBars: View {
    @Environment(\.theme) private var theme
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(spacing: 0) {
            if let message = model.errorMessage {
                bar(systemImage: "exclamationmark.triangle.fill", color: theme.danger) {
                    Text(message).textSelection(.enabled).lineLimit(4)
                } actions: {
                    Button("Ask Claude…") { model.askClaude(problem: message) }
                    Button { model.errorMessage = nil } label: { Image(systemName: "xmark") }
                        .buttonStyle(.borderless)
                        .help("Close")
                        .accessibilityLabel("Close")
                }
            }
            if let repository = model.pendingClone {
                bar(systemImage: "icloud.and.arrow.down", color: theme.accent) {
                    Text(model.isCloningPending ? "Cloning \(repository.nameWithOwner)… " + model.cloneLog.lastLine
                         : "Clone \(repository.nameWithOwner) from GitHub into the workspace folder?")
                        .lineLimit(1)
                } actions: {
                    if model.isCloningPending {
                        ProgressView().controlSize(.small)
                    } else {
                        Button("Clone") { model.clonePending() }
                        Button { model.pendingClone = nil } label: { Image(systemName: "xmark") }
                            .buttonStyle(.borderless)
                            .help("Close")
                            .accessibilityLabel("Close")
                    }
                }
            }
            // With VS Code hidden, the terminal is the only choice.
            if model.settings.defaultView == nil && model.selectedTarget != nil && !model.settings.hiddenViews.contains(.editor) {
                bar(systemImage: "questionmark.circle.fill", color: theme.accent) {
                    Text("Open projects in VS Code or in the terminal? Both run in the sandbox of the project. You can switch at the top of the window and change the default in the settings.")
                } actions: {
                    ForEach(WorkView.openable, id: \.self) { view in
                        Button(view.title) { model.settings.defaultView = view }
                    }
                }
            }
        }
    }

    private func bar<Message: View, Actions: View>(systemImage: String, color: Color,
                                                   @ViewBuilder message: () -> Message,
                                                   @ViewBuilder actions: () -> Actions) -> some View {
        HStack(spacing: 10) {
            Image(systemName: systemImage).foregroundStyle(color)
            message().frame(maxWidth: .infinity, alignment: .leading)
            actions()
        }
        .font(.callout)
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(color.opacity(0.12))
        .overlay(alignment: .bottom) { Divider() }
    }
}
