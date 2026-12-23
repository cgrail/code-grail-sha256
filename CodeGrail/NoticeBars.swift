import SwiftUI
import WorkspaceCore

/// Bars at the top of the content, in place of alerts: the last error, a link to a port that is not forwarded, and the question for the default view.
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
            if let notice = model.portNotice {
                bar(systemImage: "powerplug", color: theme.warning) {
                    Text("No server of the container is forwarded on port \(String(notice.port)). Start the server, or forward the port anyway.")
                } actions: {
                    Button("Forward Port \(String(notice.port))") { model.forwardPort(of: notice) }
                        .help("Forward the port of this container to the Mac, then open \(notice.link)")
                    Button { model.portNotice = nil } label: { Image(systemName: "xmark") }
                        .buttonStyle(.borderless)
                        .help("Close")
                        .accessibilityLabel("Close")
                }
            }
            // With VS Code or the terminal hidden, there is no choice.
            if model.settings.defaultView == nil && model.selectedTarget != nil && model.settings.hiddenViews.allSatisfy({ !WorkView.openable.contains($0) }) {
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
