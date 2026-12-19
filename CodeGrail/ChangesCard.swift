import SwiftUI
import WorkspaceCore

/// The files of a worktree that are not committed, and the main branch with the buttons
/// that update, rebase, merge or reset the branch.
struct ChangesCard: View {
    @Environment(AppModel.self) private var model
    let target: EditorTarget
    @State private var files: [ChangedFile] = []
    @State private var mainStatus: MainStatus?
    @State private var isSyncing = false
    @State private var confirmsReset = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Changes").font(.title3.weight(.semibold))
                if !files.isEmpty { Text("\(files.count)").chip() }
                Spacer()
                Button("Show in Git") { model.terminals.pickedViews[target.path] = .history }.buttonStyle(.borderless)
            }
            // Also for the main branch itself: its local commits can differ from those of origin.
            if let mainStatus {
                mainBox(mainStatus)
            }
            if files.isEmpty {
                Text("No changes. The files are the same as in the last commit.").foregroundStyle(.secondary)
            }
            VStack(alignment: .leading, spacing: 6) {
                ForEach(files.prefix(8)) { file in
                    HStack(spacing: 8) {
                        Text(file.status).font(.caption.monospaced().weight(.semibold))
                            .foregroundStyle(color(of: file.status))
                            .frame(width: 18, height: 18)
                            .background(color(of: file.status).opacity(0.12), in: RoundedRectangle(cornerRadius: 4))
                        Text(file.path).font(.callout.monospaced()).lineLimit(1).truncationMode(.head)
                            .help(file.oldPath.map { "Renamed from \($0)" } ?? file.path)
                    }
                }
                if files.count > 8 {
                    Text("and \(files.count - 8) more").font(.callout).foregroundStyle(.secondary)
                }
            }
        }
        .card()
        .confirmationDialog("Reset \(target.branch ?? "the branch") to \(mainStatus?.main ?? "the main branch")?", isPresented: $confirmsReset) {
            if let mainStatus {
                Button("Reset", role: .destructive) { run(.reset, main: mainStatus.main) }
            }
        } message: {
            if let mainStatus { Text(resetMessage(mainStatus)) }
        }
        .task(id: target.path) {
            // The container can commit or change files at any time.
            while !Task.isCancelled {
                if !isSyncing { await reload() }
                try? await Task.sleep(for: .seconds(5))
            }
        }
    }

    private func reload() async {
        mainStatus = await model.gitSync.mainStatus(of: target)
        files = (try? await WorkingChanges(runner: model.runner).files(in: target.path)) ?? []
    }

    private func color(of status: String) -> Color {
        switch status {
        case "A", "?": .green
        case "D": .red
        default: .orange
        }
    }

    /// The main branch, how far the branch is from it, and the buttons that bring the branch up to date.
    private func mainBox(_ status: MainStatus) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text("Main Branch").font(.caption.weight(.medium)).textCase(.uppercase).kerning(1).foregroundStyle(.secondary)
                Text(status.main).font(.body.monospaced())
                if status.sync.label.isEmpty {
                    Label("Up to date", systemImage: "checkmark").foregroundStyle(.green).chip(.green)
                } else {
                    Text(status.sync.label).monospacedDigit().foregroundStyle(.orange).chip(.orange)
                }
            }
            HStack {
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
                if isSyncing { ProgressView().controlSize(.small) }
            }
            if status.hasChanges {
                Text("The worktree has changes that are not committed. Commit or reset them to update the branch.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(.separator))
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
