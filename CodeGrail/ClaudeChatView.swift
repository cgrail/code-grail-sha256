import SwiftUI
import WorkspaceCore

/// **Claude** as a chat: questions to Claude Code on the Mac in the workspace folder, and its answers.
/// The switch in the toolbar shows Claude Code in the terminal instead.
struct ClaudeChatView: View {
    @Environment(\.theme) private var theme
    @Environment(AppModel.self) private var model
    @State private var question = ""
    @FocusState private var fieldFocused: Bool

    private var chat: ClaudeChat { model.claudeChats.selected }

    var body: some View {
        GeometryReader { geometry in
            // The margins keep the rows 760 points wide, and the scroll bar stays at the window edge.
            let margin = max(24, (geometry.size.width - 760) / 2)
            VStack(spacing: 0) {
                tabBar
                Divider()
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 16) {
                            header
                            ForEach(chat.messages) { message in
                                row(message).id(message.id)
                            }
                            if chat.isAsking {
                                HStack(spacing: 8) {
                                    ProgressView().controlSize(.small)
                                    Text("Claude is thinking…").foregroundStyle(.secondary)
                                }
                            }
                        }
                        .padding(.vertical, 24)
                    }
                    .contentMargins(.horizontal, margin, for: .scrollContent)
                    .onChange(of: chat.messages.count, initial: true) {
                        if let last = chat.messages.last { withAnimation { proxy.scrollTo(last.id, anchor: .bottom) } }
                    }
                }
                Divider()
                field.padding(.horizontal, margin).padding(.vertical, 12)
            }
        }
        .background(theme.page)
        .onAppear { fieldFocused = true }
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 16) {
            PageIcon(systemImage: "sparkle")
            VStack(alignment: .leading, spacing: 8) {
                Text("Claude").font(.largeTitle.weight(.bold))
                Text("Claude Code on the Mac answers in the workspace folder. It can read the files, but it cannot change them.")
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
    }

    /// The chats as tabs with a **+** after the last tab, like the tabs of the terminal.
    private var tabBar: some View {
        HStack(spacing: 2) {
            ForEach(model.claudeChats.chats) { tab in
                let isSelected = tab.id == model.claudeChats.selectedID
                HStack(spacing: 6) {
                    Label(tab.title, systemImage: "bubble.left").lineLimit(1)
                    if tab.isAsking { ProgressView().controlSize(.mini) }
                    Button { model.claudeChats.close(tab.id) } label: {
                        Image(systemName: "xmark").font(.caption2)
                    }
                    .buttonStyle(.plain)
                    .help("Close this chat. Claude forgets its questions.")
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(isSelected ? AnyShapeStyle(.quaternary) : AnyShapeStyle(.clear), in: RoundedRectangle(cornerRadius: 6))
                .contentShape(Rectangle())
                .onTapGesture { model.claudeChats.selectedID = tab.id }
            }
            Button {
                model.claudeChats.add()
                fieldFocused = true
            } label: {
                Image(systemName: "plus").frame(width: 24, height: 22).contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .help("Start a new chat in a new tab. Claude does not know the questions of the other tabs.")
            .accessibilityLabel("New Chat")
            Spacer()
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
    }

    @ViewBuilder
    private func row(_ message: ClaudeChat.Message) -> some View {
        switch message.role {
        case .user:
            Text(message.text)
                .textSelection(.enabled)
                .padding(10)
                .background(theme.accent.opacity(0.15), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .frame(maxWidth: .infinity, alignment: .trailing)
        case .claude:
            // Inline Markdown only: the text shows no images, so an answer cannot load a URL.
            Text((try? AttributedString(markdown: message.text,
                                        options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)))
                 ?? AttributedString(message.text))
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
        case .error:
            Label(message.text, systemImage: "exclamationmark.triangle")
                .foregroundStyle(theme.danger)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var field: some View {
        HStack(alignment: .bottom, spacing: 8) {
            TextField("Ask Claude", text: $question, axis: .vertical)
                .lineLimit(1...8)
                .textFieldStyle(.roundedBorder)
                .focused($fieldFocused)
                .onSubmit(send)
            Button(action: send) {
                Image(systemName: "arrow.up.circle.fill").font(.title2)
            }
            .buttonStyle(.borderless)
            .disabled(question.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || chat.isAsking)
            .help("Send the question (Return)")
        }
    }

    private func send() {
        let text = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !chat.isAsking else { return }
        question = ""
        model.sendToClaude(text)
    }
}
