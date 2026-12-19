import SwiftUI
import WorkspaceCore

/// The files of a worktree that are not committed, with their folder and their status.
struct ChangesCard: View {
    let files: [ChangedFile]
    let mainStatus: MainStatus?
    /// Opens the changes in **Git**, with their diffs and the commit form.
    let review: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            CardHeader("Changed files", systemImage: "doc.on.doc", count: files.count) {
                Button("Review", action: review).buttonStyle(.link)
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
                row(file)
            }
            if files.count > 8 {
                Text("and \(files.count - 8) more").foregroundStyle(.secondary)
            }
        }
        .card()
    }

    private func row(_ file: ChangedFile) -> some View {
        let url = URL(fileURLWithPath: file.path)
        let folder = url.deletingLastPathComponent().relativePath
        let color: Color = switch file.status {
        case "A", "?": .green
        case "D", "U": .red
        default: .blue
        }
        return HStack(spacing: 12) {
            Image(systemName: "doc").foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 2) {
                Text(url.lastPathComponent).fontWeight(.medium).lineLimit(1)
                Text(folder == "." || folder.isEmpty ? "Project folder" : folder)
                    .foregroundStyle(.secondary).lineLimit(1).truncationMode(.head)
            }
            .help(file.oldPath.map { "Renamed from \($0)" } ?? file.path)
            Spacer()
            Text(file.statusName)
                .font(.caption.weight(.medium))
                .foregroundStyle(color)
                .padding(.horizontal, 8).padding(.vertical, 3)
                .background(color.opacity(0.12), in: Capsule())
        }
    }
}

/// The buttons that update the branch from the main branch, rebase it, merge it or reset it.
struct MainSyncButtons: View {
    @Environment(AppModel.self) private var model
    let target: EditorTarget
    let status: MainStatus
    @Binding var isSyncing: Bool
    /// Reads the status again after an action.
    let reload: () async -> Void
    @State private var confirmsReset = false

    var body: some View {
        HStack {
            if isSyncing { ProgressView().controlSize(.small) }
            if status.sync.ahead == 0 {
                Button(MainSyncAction.update.title(main: status.main)) { run(.update, main: status.main) }
                    .syncHelp(status.blocker(for: .update), isSyncing: isSyncing)
            } else {
                combineMenu(status)
            }
            if status.hasChanges {
                Button(MainSyncAction.reset.title(main: status.main)) { confirmsReset = true }
                    .disabled(isSyncing)
            }
        }
        .confirmationDialog("Reset \(target.branch ?? "the branch") to \(status.main)?", isPresented: $confirmsReset) {
            Button("Reset", role: .destructive) { run(.reset, main: status.main) }
        } message: {
            Text(resetMessage(status))
        }
    }

    /// Rebase or merge, whichever is the default, with both and the default setting in its menu.
    private func combineMenu(_ status: MainStatus) -> some View {
        @Bindable var model = model
        let chosen = model.settings.mainSyncDefault
        return Menu(chosen.title(main: status.main)) {
            ForEach([MainSyncAction.rebase, .merge], id: \.self) { action in
                Button(action.title(main: status.main)) { run(action, main: status.main) }
            }
            Divider()
            Picker("Default", selection: $model.settings.mainSyncDefault) {
                Text("Rebase").tag(MainSyncAction.rebase)
                Text("Merge").tag(MainSyncAction.merge)
            }
        } primaryAction: {
            run(chosen, main: status.main)
        }
        .fixedSize()
        .syncHelp(status.blocker(for: chosen), isSyncing: isSyncing)
    }

    private func resetMessage(_ status: MainStatus) -> String {
        let files = status.changedFiles
        var lines = ["These files lose their changes. New files are deleted."]
        lines += files.prefix(3).map { "• " + $0 }
        if files.count > 3 { lines.append("and \(files.count - 3) more") }
        if status.sync.ahead > 0 {
            lines.append("The branch also loses its \(status.sync.ahead) own commits. Commits that you pushed stay on the remote.")
        }
        return lines.joined(separator: "\n")
    }

    private func run(_ action: MainSyncAction, main: String) {
        isSyncing = true
        Task {
            await model.sync(target, with: main, action)
            await reload()
            isSyncing = false
        }
    }
}

private extension View {
    /// Dims a main branch control that cannot run, and tells why when the pointer is over it.
    func syncHelp(_ blocker: String?, isSyncing: Bool) -> some View {
        disabled(blocker != nil || isSyncing).help(blocker ?? "")
    }
}
