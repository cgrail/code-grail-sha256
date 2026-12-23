import SwiftUI
import WorkspaceCore

/// The next commit at the top of the timeline. It always shows, so a typed message stays when the user selects a commit.
/// A message field commits all changes of the worktree in `path`, and asks Claude Code for a message.
struct CommitForm: View {
    @Environment(\.theme) private var theme
    @Environment(AppModel.self) private var model
    let path: String
    let files: [ChangedFile]
    let lines: LineCounts?
    let selected: Bool
    /// `false` while **Changed files** has the keyboard focus. Then the selected title is gray, like in a Finder column without it.
    let active: Bool
    /// Shows the changes in **Changed files** and the diff.
    let select: () -> Void
    let onCommit: () async -> Void
    @State private var message = ""
    @State private var isWorking = false
    @State private var error: String?
    @FocusState private var typing: Bool
    @State private var hovering = false
    @State private var expanded = false

    private var count: Int { files.count }

    /// The selection color, or gray while **Changed files** has the keyboard focus.
    private var emphasized: Bool { selected && (active || typing) }
    private var titleFill: Color { emphasized ? theme.selection : theme.inactiveSelection }

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            TimelineDot(color: selected ? theme.selection : .secondary.opacity(0.6), filled: selected, dashed: !selected)
                .padding(.top, 14)
            card
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        // The dashed line leaves the dot and leads down to the commits.
        .timelineRail(color: .secondary.opacity(0.3), dashed: true, top: 34)
        // A click anywhere on the row selects the changes. The buttons and the field still work.
        .contentShape(Rectangle())
        .simultaneousGesture(TapGesture().onEnded { if count > 0 { select() } })
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: 0) {
            // When selected, the title has the selection color of the commits, and the form stays below it.
            HStack(spacing: 6) {
                Text(count == 0 ? "No uncommitted changes" : "Uncommitted changes").fontWeight(.semibold)
                if count > 0 {
                    Text("· " + fileCount(count)).foregroundStyle(emphasized ? theme.onSelection : theme.accent)
                    if let lines { LineCountsText(counts: lines, onSelection: emphasized) }
                }
                Spacer(minLength: 0)
                if count > 0 {
                    DiscardAllButton(files: files, path: path) { await onCommit() }
                        .foregroundStyle(emphasized ? theme.onSelection : theme.danger)
                }
            }
            .lineLimit(1)
            .padding(10)
            .foregroundStyle(emphasized ? theme.onSelection : Color.primary)
            .background(selected ? titleFill : .clear)
            if count > 0 {
                form.padding([.horizontal, .bottom], 10).padding(.top, selected ? 10 : 0)
            }
        }
        .background(Color.secondary.opacity(0.05))
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay {
            RoundedRectangle(cornerRadius: 8)
                .strokeBorder(selected ? titleFill : Color(nsColor: .separatorColor), lineWidth: selected ? 1.5 : 1)
        }
        // Gray and faint while a commit is selected, so it is clear that the right side shows the commit.
        // The pointer brings the colors back, to show that a click selects the changes.
        .saturation(selected || hovering ? 1 : 0)
        .opacity(selected || hovering ? 1 : 0.55)
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.15), value: hovering)
    }

    private var form: some View {
        VStack(alignment: .leading, spacing: 10) {
            TextField("Commit message", text: $message, axis: .vertical)
                .lineLimit(expanded ? 12...30 : 3...6)
                .textFieldStyle(.roundedBorder)
                .focused($typing)
                .onChange(of: typing) { if typing { select() } }
            HStack {
                Button("Write with Claude", systemImage: "sparkles") { work { message = try await suggestion() } }
                    .help("Claude Code on the Mac writes a message from the diff")
                Button { expanded.toggle() } label: {
                    Image(systemName: expanded ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right")
                }
                    .buttonStyle(.borderless)
                    .help(expanded ? "Make the message field small" : "Make the message field large")
                    .accessibilityLabel(expanded ? "Make the message field small" : "Make the message field large")
                Spacer()
                if isWorking { ProgressView().controlSize(.small) }
                if pushTarget != nil {
                    Toggle("Push", isOn: Bindable(model).settings.pushesAfterCommit)
                        .toggleStyle(.checkbox)
                        .help("Push the branch after each commit")
                }
                Button(WorkingChanges.commitTitle(count: count, pushes: pushes)) { work { try await commit(message) } }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.return, modifiers: .command)
                    .disabled(hasNoMessage)
                    .help(pushes ? "Stage all changes and new files, commit them and push the branch"
                                 : "Stage all changes and new files, and commit them")
            }
            .disabled(isWorking)
            Button {
                work {
                    // The commit gets the text itself: the state is gone when the user shows another folder in the meantime.
                    let text = try await suggestion()
                    message = text
                    try await commit(text)
                }
            } label: {
                Label(WorkingChanges.claudeCommitTitle(pushes: pushes), systemImage: "sparkles").frame(maxWidth: .infinity)
            }
            .keyboardShortcut(.return, modifiers: [.command, .shift])
            // A typed message must not get lost.
            .disabled(isWorking || !hasNoMessage)
            .help("Claude Code on the Mac writes the message from the diff. Then the app commits all changes and new files"
                  + (pushes ? " and pushes the branch" : "") + ", without a question. It works when the message field is empty.")
            if let error {
                Text(error).foregroundStyle(theme.danger).textSelection(.enabled)
            }
        }
    }

    /// The folder of the form when it is on a branch, so that it can push.
    private var pushTarget: EditorTarget? {
        model.snapshot?.target(withPath: path).flatMap { $0.branch == nil ? nil : $0 }
    }

    private var pushes: Bool { model.settings.pushesAfterCommit && pushTarget != nil }

    private func work(_ action: @escaping () async throws -> Void) {
        isWorking = true
        error = nil
        Task {
            do { try await action() } catch { self.error = error.localizedDescription }
            isWorking = false
        }
    }

    private var hasNoMessage: Bool { message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    private func suggestion() async throws -> String {
        try await WorkingChanges(runner: model.runner).suggestMessage(in: path)
    }

    private func commit(_ text: String) async throws {
        try await WorkingChanges(runner: model.runner).commit(message: text, identity: await model.gitIdentity(), in: path)
        message = ""
        await onCommit()
        if pushes, let pushTarget { await model.push(pushTarget) }
    }
}
