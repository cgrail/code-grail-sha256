import SwiftUI
import WorkspaceCore

/// The next commit at the top of the timeline. It always shows, so a typed message stays when the user selects a commit.
/// A message field commits all changes of the worktree in `path`, and asks Claude Code for a message.
struct CommitForm: View {
    @Environment(\.theme) private var theme
    @Environment(AppModel.self) private var model
    let path: String
    let count: Int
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
                .lineLimit(3...6)
                .textFieldStyle(.roundedBorder)
                .focused($typing)
                .onChange(of: typing) { if typing { select() } }
            HStack {
                Button("Write with Claude", systemImage: "sparkles") { work(suggest) }
                    .help("Claude Code on the Mac writes a message from the diff")
                Button { expanded = true } label: { Image(systemName: "arrow.up.left.and.arrow.down.right") }
                    .buttonStyle(.borderless)
                    .help("Write the message in a large window")
                    .accessibilityLabel("Write the message in a large window")
                Spacer()
                if isWorking { ProgressView().controlSize(.small) }
                Button(count == 1 ? "Commit 1 File" : "Commit \(count) Files") { work(commit) }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.return, modifiers: .command)
                    .disabled(message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .help("Stage all changes and new files, and commit them")
            }
            .disabled(isWorking)
            if let error {
                Text(error).foregroundStyle(theme.danger).textSelection(.enabled)
            }
        }
        .sheet(isPresented: $expanded) { CommitMessageSheet(message: $message) }
    }

    private func work(_ action: @escaping () async throws -> Void) {
        isWorking = true
        error = nil
        Task {
            do { try await action() } catch { self.error = error.localizedDescription }
            isWorking = false
        }
    }

    private func suggest() async throws {
        message = try await WorkingChanges(runner: model.runner).suggestMessage(in: path)
    }

    private func commit() async throws {
        try await WorkingChanges(runner: model.runner).commit(message: message, identity: await model.gitIdentity(), in: path)
        message = ""
        await onCommit()
    }
}

/// The commit message in a large window. It edits the same message as the field.
private struct CommitMessageSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var message: String

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Commit message").font(.headline)
            TextEditor(text: $message)
                .font(.body)
                .scrollContentBackground(.hidden)
                .padding(6)
                .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 6))
                .overlay { RoundedRectangle(cornerRadius: 6).strokeBorder(Color(nsColor: .separatorColor)) }
            HStack {
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.return, modifiers: .command)
            }
        }
        .padding(20)
        .frame(minWidth: 560, idealWidth: 720, minHeight: 380, idealHeight: 520)
    }
}
