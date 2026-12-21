import SwiftUI
import WorkspaceCore

/// **History** in **Git**: the commits with a filter for their messages.
/// When the selected commit scrolls out of view, a copy of it stays at the top or bottom edge. A click on the copy scrolls back to it.
struct GitHistoryList<Actions: View>: View {
    @Environment(AppModel.self) private var model
    let commits: [Commit]
    /// An error that git gave instead of the commits.
    let message: String?
    @Binding var selectedHash: Commit.ID?
    /// The commit to scroll to. `nil` while the changes show.
    let revealed: Commit.ID?
    /// ↑ on the first commit selects the changes above the list.
    let hasChanges: Bool
    /// → moves the keyboard focus to **Changed files** when it has files.
    let hasFiles: Bool
    /// `true` while **History** gets the arrow keys and shows its selection in the selection color.
    let active: Bool
    /// Gives a column the selection color and the arrow keys.
    let activate: (GitPane) -> Void
    /// The buttons between the title and the first commit. They do not scroll with the commits.
    @ViewBuilder let actions: Actions
    @State private var filter = ""
    @State private var pinned: PinnedEdge?
    @State private var listFrame = CGRect.zero
    @State private var selectedFrame = CGRect.zero
    /// Where the rows start and how wide they are, without the scroll bar. The pinned copy takes the same place.
    @State private var rowSpan = CGRect.zero
    @State private var reveals = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Label("History", systemImage: "clock.arrow.circlepath").fixedSize()
                FilterField(text: $filter, prompt: "Filter messages", focusRequests: model.findRequests[.history, default: 0])
                    .help("Show only the commits whose message has this text, or whose commit ID starts with it")
            }
            .gitPaneHeader()
            Divider()
            actions
            if let message {
                Text(message).foregroundStyle(.secondary).padding(16)
                Spacer()
            } else {
                list
            }
        }
    }

    private var list: some View {
        GitList(items: shownCommits, selection: revealed, reveals: reveals) { commit in
            GitCommitRow(commit: commit, selected: selectedHash == commit.id, active: active)
                .onTapGesture {
                    selectedHash = commit.id
                    activate(.history)
                }
                .accessibilityAddTraits(selectedHash == commit.id ? [.isButton, .isSelected] : .isButton)
                .onGeometryChange(for: CGRect.self) {
                    let frame = $0.frame(in: .global)
                    return CGRect(x: frame.minX, y: 0, width: frame.width, height: 0)
                } action: { rowSpan = $0 }
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame in
                    guard commit.id == selectedHash else { return }
                    selectedFrame = frame
                    pinned = PinnedEdge.of(row: frame, in: listFrame)
                }
                .onDisappear {
                    // The lazy stack can take a row away before it reports the row outside the list.
                    if commit.id == selectedHash, pinned == nil {
                        pinned = PinnedEdge.afterHiding(row: selectedFrame, in: listFrame)
                    }
                }
        }
        .onArrowKeys { key in
            guard active else { return false }
            switch key {
            case .up: return move(-1)
            case .down: return move(1)
            case .right:
                guard hasFiles else { return false }
                activate(.files)
                return true
            case .left, .escape: return false
            }
        }
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { listFrame = $0 }
        // The user selects a row that shows, and the list scrolls to a selection from Overview.
        .onChange(of: selectedHash) { pinned = nil }
        .accessibilityLabel("Git history")
        .overlay(alignment: pinned == .bottom ? .bottom : .top) { pinnedCopy }
        .overlay {
            if !commits.isEmpty, !commits.contains(where: { $0.matches(filter) }) {
                Text("No commit matches the filter.").foregroundStyle(.secondary)
            }
        }
    }

    private var shownCommits: [Commit] { commits.filter { $0.matches(filter) } }

    /// Selects the commit `step` rows above or below the selected one. From the changes, it selects the first commit.
    private func move(_ step: Int) -> Bool {
        guard let next = ListSelection.move(from: selectedHash, by: step, in: shownCommits.map(\.id),
                                            above: hasChanges ? WorkingChanges.id : nil) else { return false }
        selectedHash = next
        return true
    }

    @ViewBuilder
    private var pinnedCopy: some View {
        if let pinned, let commit = commits.first(where: { $0.id == selectedHash }) {
            Button { reveals += 1 } label: {
                GitCommitRow(commit: commit, selected: true, active: active)
            }
            .buttonStyle(.plain)
            .background(Color(nsColor: .textBackgroundColor))
            .frame(width: rowSpan.width)
            .padding(.leading, rowSpan.minX - listFrame.minX)
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay(alignment: pinned == .top ? .bottom : .top) { Divider() }
            .shadow(color: .black.opacity(0.12), radius: 4, y: pinned == .top ? 2 : -2)
            .help("Scroll to the selected commit")
            .transition(.opacity)
        }
    }
}
