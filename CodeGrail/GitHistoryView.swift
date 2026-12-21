import SwiftUI
import WorkspaceCore

/// The commits of the branch in `path`, the files that the selected commit changed, and the diff of the selected file.
/// The form of the next commit stays above the history. Select it to see the changes that are not committed.
/// Git runs on the Mac, so the container need not run.
struct GitHistoryView: View {
    @Environment(AppModel.self) private var model
    let path: String
    @State private var commits: [Commit] = []
    @State private var message: String?
    @State private var workingFiles: [ChangedFile] = []
    @State private var workingLines: LineCounts?
    @State private var selectedHash: Commit.ID?
    @State private var files: [ChangedFile] = []
    @State private var selectedFile: ChangedFile.ID?
    @State private var lines: [DiffLine]?
    @State private var diffMessage: String?
    @AppStorage(DiffView.whitespaceKey) private var showsWhitespace = true
    /// The list that gets the arrow keys and shows its selection in the selection color. The other list shows it in gray.
    @State private var activePane = GitPane.history
    /// The lengths of the panes that the user dragged. 0 is the standard length for the size of the window.
    @AppStorage("gitHistoryWidth") private var draggedHistoryWidth = 0.0
    @AppStorage("gitFilesWidth") private var draggedFilesWidth = 0.0
    @AppStorage("gitTopHeight") private var draggedTopHeight = 0.0
    /// The length of the pane when the current drag of a divider started.
    @State private var lengthAtDragStart: Double?

    private var showsChanges: Bool { selectedHash == WorkingChanges.id }
    private var shownFiles: [ChangedFile] { showsChanges ? workingFiles : files }

    var body: some View {
        GeometryReader { proxy in
            let width = Double(proxy.size.width)
            let wide = width >= 820
            // The smallest and the largest length of each pane that the user can drag.
            let historyRange = (200.0, width - (wide ? 360 : 200))
            let historyWidth = SplitSizes.length(dragged: draggedHistoryWidth,
                                                 standard: wide ? min(425, max(240, width * 0.29)) : min(320, width * 0.43),
                                                 minimum: historyRange.0, maximum: historyRange.1)
            let filesRange = (140.0, width - historyWidth - 220)
            let filesWidth = SplitSizes.length(dragged: draggedFilesWidth, standard: min(280, max(180, width * 0.17)),
                                               minimum: filesRange.0, maximum: filesRange.1)
            let topRange = (150.0, Double(proxy.size.height) - 120)
            let topHeight = SplitSizes.length(dragged: draggedTopHeight, standard: min(386, proxy.size.height * 0.5),
                                              minimum: topRange.0, maximum: topRange.1)
            let diff = DiffView(title: selectedFile ?? "", lines: lines, message: diffMessage,
                                leave: activePane == .diff ? { activate(.files) } : nil)
            // The timeline keeps its place in both layouts, so a typed message stays when the window changes size.
            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    timeline.frame(width: historyWidth)
                    divider(.horizontal, $draggedHistoryWidth, now: historyWidth, range: historyRange)
                    VStack(spacing: 0) {
                        if showsChanges {
                            GitChangesSummary(count: workingFiles.count, lines: workingLines).frame(height: 76)
                        } else if let commit = commits.first(where: { $0.id == selectedHash }) {
                            // Grows with the lines of the body, up to 3.
                            GitCommitSummary(commit: commit)
                        } else {
                            Color.clear.frame(height: 76)
                        }
                        Divider()
                        HStack(spacing: 0) {
                            changedFiles.frame(width: wide ? filesWidth : nil)
                            if wide {
                                divider(.horizontal, $draggedFilesWidth, now: filesWidth, range: filesRange)
                                diff
                            }
                        }
                    }
                }
                .frame(height: wide ? nil : topHeight)
                if !wide {
                    divider(.vertical, $draggedTopHeight, now: topHeight, range: topRange)
                    diff
                }
            }
        }
        .background(Color(nsColor: .textBackgroundColor))
        .readsHistory(of: path, runner: model.runner, into: $commits, message: $message)
        .task(id: path) {
            var request = model.terminals.gitSelection.removeValue(forKey: path)
            // The container can change files at any time.
            while !Task.isCancelled {
                await readChanges()
                if let selection = request {
                    request = nil
                    if selection.commit == WorkingChanges.id {
                        if !workingFiles.isEmpty {
                            selectedHash = WorkingChanges.id
                            selectedFile = workingFiles.first { $0.id == selection.file }?.id
                        }
                    } else {
                        selectedHash = selection.commit
                    }
                }
                try? await Task.sleep(for: .seconds(5))
            }
        }
        .onChange(of: commits) { keepSelection() }
        .onChange(of: workingFiles) {
            if showsChanges { keepSelection() }
            if showsChanges, !workingFiles.contains(where: { $0.id == selectedFile }) { selectedFile = workingFiles.first?.id }
        }
        .task(id: selectedHash) {
            files = []
            if !showsChanges {
                selectedFile = nil
            } else if !workingFiles.contains(where: { $0.id == selectedFile }) {
                selectedFile = workingFiles.first?.id
            }
            diffMessage = nil
            guard let selectedHash, !showsChanges else { return }
            do {
                let changed = try await GitHistory(runner: model.runner).changedFiles(of: selectedHash, in: path)
                guard !Task.isCancelled else { return }
                files = changed
                selectedFile = files.first?.id
            } catch {
                guard !Task.isCancelled else { return }
                diffMessage = error.localizedDescription
            }
        }
        .task(id: [selectedHash, selectedFile, String(showsWhitespace)]) {
            lines = nil
            guard let selectedHash, let file = shownFiles.first(where: { $0.id == selectedFile }) else { return }
            diffMessage = nil
            repeat {
                do {
                    let diff = showsChanges
                        ? try await WorkingChanges(runner: model.runner).diff(of: file, in: path, ignoresWhitespace: !showsWhitespace)
                        : try await GitHistory(runner: model.runner).diff(of: selectedHash, file: file, in: path, ignoresWhitespace: !showsWhitespace)
                    guard !Task.isCancelled else { return }
                    lines = diff
                } catch {
                    guard !Task.isCancelled else { return }
                    diffMessage = error.localizedDescription
                }
                // A commit does not change, but the file of the changes can.
                guard showsChanges else { return }
                try? await Task.sleep(for: .seconds(5))
            } while !Task.isCancelled
        }
    }

    /// The form of the next commit at the top of the timeline, above the commits.
    /// A divider that sets `length` to the dragged length of the pane before it, kept in `range`.
    private func divider(_ axis: Axis, _ length: Binding<Double>, now: Double, range: (Double, Double)) -> some View {
        SplitDivider(axis: axis, moved: { moved in
            let start = lengthAtDragStart ?? now
            lengthAtDragStart = start
            // A drag to 0 or less gives the minimum, not the standard length.
            length.wrappedValue = SplitSizes.length(dragged: start + moved, standard: range.0, minimum: range.0, maximum: range.1)
        }, ended: { lengthAtDragStart = nil })
    }

    private var timeline: some View {
        VStack(spacing: 0) {
            CommitForm(path: path, count: workingFiles.count, lines: workingLines, selected: showsChanges,
                       active: activePane == .history, select: { selectedHash = WorkingChanges.id }) { await reload() }
                .id(path)
            if let target = model.snapshot?.target(withPath: path), target.branch != nil,
               BranchSync.pushTitle(model.branchSyncs[path]) != nil {
                HStack {
                    Label(model.branchSyncs[path].map { "\($0.ahead) \($0.ahead == 1 ? "commit" : "commits") not pushed" } ?? "The branch is not on the remote", systemImage: "arrow.up.circle")
                        .foregroundStyle(.secondary)
                    Spacer()
                    PushButton(target: target).controlSize(.small)
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 6)
            }
            GitHistoryList(commits: commits, message: message, selectedHash: $selectedHash,
                           revealed: showsChanges ? nil : selectedHash, hasChanges: !workingFiles.isEmpty,
                           hasFiles: !shownFiles.isEmpty, active: activePane == .history, activate: activate)
        }
    }

    private var changedFiles: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Text("Changed files")
                Text("\(shownFiles.count)").font(.callout.weight(.medium))
                    .padding(.horizontal, 7).padding(.vertical, 1)
                    .background(.secondary.opacity(0.13), in: Capsule())
                if showsChanges && !workingFiles.isEmpty {
                    Spacer()
                    DiscardAllButton(files: workingFiles, path: path) { await readChanges() }
                }
            }
            .gitPaneHeader()
            Divider()
            if showsChanges { IgnoreBar(files: workingFiles, path: path) { await readChanges() } }
            GitList(items: shownFiles, selection: selectedFile) { file in
                ChangedFileRow(file: file, inGit: true)
                    .padding(.horizontal, 14)
                    .frame(height: 34)
                    .gitSelected(file.id == selectedFile, active: activePane == .files, inset: 3)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        selectedFile = file.id
                        activate(.files)
                    }
                    .accessibilityAddTraits(file.id == selectedFile ? [.isButton, .isSelected] : .isButton)
                    .help(file.oldPath.map { $0 + " → " + file.path } ?? file.path)
                    .gitSeparator()
                    .changedFileMenu(file, in: path, enabled: showsChanges) { await readChanges() }
            }
            .onArrowKeys { key in
                guard activePane == .files else { return false }
                switch key {
                case .up: return moveFile(-1)
                case .down: return moveFile(1)
                case .left:
                    activate(.history)
                    return true
                case .right:
                    guard lines?.isEmpty == false else { return false }
                    activate(.diff)
                    return true
                case .escape: return false
                }
            }
            .accessibilityLabel("Changed files")
            // Give each commit its own list when the selection and file set change together.
            .id(selectedHash)
        }
    }

    /// Gives `column` the selection color and the arrow keys. The keys come only while no other view, like the sidebar
    /// or a text field, has the keyboard focus.
    private func activate(_ column: GitPane) {
        activePane = column
        NSApp.keyWindow?.makeFirstResponder(nil)
    }

    private func moveFile(_ step: Int) -> Bool {
        guard let next = ListSelection.move(from: selectedFile, by: step, in: shownFiles.map(\.id)) else { return false }
        selectedFile = next
        return true
    }

    /// Selects the first commit when the selected row is gone.
    private func keepSelection() {
        let exists = showsChanges ? !workingFiles.isEmpty : commits.contains(where: { $0.id == selectedHash })
        if selectedHash == nil || !exists { selectedHash = commits.first?.id }
    }

    /// Reads the history and the changes again after a commit, and selects the new commit.
    private func reload() async {
        commits = (try? await GitHistory(runner: model.runner).commits(in: path)) ?? commits
        await readChanges()
        selectedHash = commits.first?.id
    }

    private func readChanges() async {
        let changes = WorkingChanges(runner: model.runner)
        workingFiles = (try? await changes.files(in: path)) ?? []
        // So that the number at the top of the window changes with a commit at once.
        model.changedFileCounts[path] = workingFiles.count
        workingLines = try? await changes.lineCounts(in: path)
        if let target = model.snapshot?.target(withPath: path) { await model.refreshSync(of: target) }
    }
}

extension View {
    func gitPaneHeader() -> some View {
        font(.body.weight(.semibold))
            .padding(.horizontal, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: 42)
            .background(Color.secondary.opacity(0.07))
    }
}
