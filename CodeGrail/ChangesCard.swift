import SwiftUI
import WorkspaceCore

/// The files of a worktree that are not committed, with their folder and their status.
struct ChangesCard: View {
    let files: [ChangedFile]
    let mainStatus: MainStatus?
    /// Opens the changes in **Git**, with their diffs and the commit form.
    let review: (ChangedFile.ID?) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            CardHeader("Changed files", systemImage: "doc.on.doc", count: files.count) {
                Button("Review") { review(nil) }.buttonStyle(.link)
            }
            // The changes block the main branch buttons only when the branch is behind.
            if !files.isEmpty, let mainStatus, mainStatus.sync.behind > 0 {
                Label("Commit or reset the changes before you update the branch.", systemImage: "info.circle")
                    .foregroundStyle(.secondary)
            }
            if files.isEmpty {
                Text("No changes. The files are the same as in the last commit.").foregroundStyle(.secondary)
            }
            ForEach(Array(files.prefix(8).enumerated()), id: \.element.id) { index, file in
                if index > 0 { Divider() }
                Button { review(file.id) } label: {
                    ChangedFileRow(file: file).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            if files.count > 8 {
                Text("and \(files.count - 8) more").foregroundStyle(.secondary)
            }
        }
        .card()
    }
}

/// The card that brings the branch up to date with the main branch: update, or rebase or merge, whichever is the default.
/// Its menu has all actions, **Reset**, and the default.
struct MainSyncButtons: View {
    @Environment(AppModel.self) private var model
    let target: EditorTarget
    let status: MainStatus
    /// Shows a short title, like **Update**, and the main branch in the line under it.
    var isCompact = false
    @Binding var isSyncing: Bool
    /// Reads the status again after an action.
    let reload: () async -> Void
    @State private var confirmsReset = false

    var body: some View {
        @Bindable var model = model
        let primary = status.sync.ahead == 0 ? MainSyncAction.update : model.settings.mainSyncDefault
        HStack(spacing: 0) {
            Button { run(primary) } label: {
                ActionCardLabel(systemImage: "arrow.triangle.pull", title: isCompact ? primary.rawValue.capitalized : primary.title(main: status.main),
                                detail: status.sync.summary + (isCompact ? " " + status.main : ""), isBusy: isSyncing)
            }
            .buttonStyle(.plain)
            .syncHelp(status.blocker(for: primary), title: primary.title(main: status.main), isSyncing: isSyncing)
            Menu {
                ForEach([MainSyncAction.update, .rebase, .merge], id: \.self) { action in
                    Button(action.title(main: status.main)) { run(action) }
                        .disabled(status.blocker(for: action) != nil)
                }
                Divider()
                Button(MainSyncAction.reset.title(main: status.main)) { confirmsReset = true }
                    .disabled(status.blocker(for: .reset) != nil)
                Divider()
                Picker("Default", selection: $model.settings.mainSyncDefault) {
                    Text("Rebase").tag(MainSyncAction.rebase)
                    Text("Merge").tag(MainSyncAction.merge)
                }
            } label: {
                Image(systemName: "chevron.down")
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .padding(.trailing, 12)
            .disabled(isSyncing)
            .help("Update, rebase, merge or reset the branch")
        }
        .actionCard()
        .confirmationDialog("Reset \(target.branch ?? "the branch") to \(status.main)?", isPresented: $confirmsReset) {
            Button("Reset", role: .destructive) { run(.reset) }
            Button(MainSyncAction.resetAndClean.title(main: status.main), role: .destructive) { run(.resetAndClean) }
        } message: {
            Text(resetMessage(status))
        }
    }

    private func resetMessage(_ status: MainStatus) -> String {
        let files = status.changedFiles
        var lines = files.isEmpty ? ["The files have no changes to lose."] : ["These files lose their changes. New files are deleted."]
        lines += files.prefix(3).map { "• " + $0 }
        if files.count > 3 { lines.append("and \(files.count - 3) more") }
        if status.sync.ahead > 0 {
            lines.append("The branch also loses its \(status.sync.ahead) own commits. Commits that you pushed stay on the remote.")
        }
        lines.append("Reset keeps the files that git ignores, like .env, dependencies and build output. "
                     + "Reset and Delete Ignored Files deletes them too. They do not go to the Trash.")
        return lines.joined(separator: "\n")
    }

    private func run(_ action: MainSyncAction) {
        isSyncing = true
        Task {
            await model.sync(target, with: status.main, action)
            await reload()
            isSyncing = false
        }
    }
}

private extension View {
    /// Dims a main branch control that cannot run. The help tells why, or else has the full title.
    func syncHelp(_ blocker: String?, title: String, isSyncing: Bool) -> some View {
        disabled(blocker != nil || isSyncing).help(blocker ?? title)
    }
}
