import SwiftUI
import WorkspaceCore

/// The views at the top of the window, like "Overview ⌘1". A row of buttons in place of a segmented control,
/// because a segmented control of macOS shows no color: the counts of **Git** are orange.
struct WorkViewTabs: View {
    @Environment(AppModel.self) private var model
    @Binding var selection: WorkView
    /// The folder whose changed files and commits **Git** counts.
    let path: String
    /// A dot shows that Claude Code in VS Code or a program in the terminal waits for the user.
    var waits: (WorkView) -> Bool = { _ in false }

    var body: some View {
        HStack(spacing: 2) {
            ForEach(model.tabs, id: \.self) { view in
                Button { selection = view } label: {
                    HStack(spacing: 5) {
                        Text(view.title)
                        if let counts = view.counts(changedFiles: model.changedFileCounts[path] ?? 0,
                                                    unpushed: model.branchSyncs[path]?.ahead ?? 0) {
                            Text(counts).fontWeight(.semibold).foregroundStyle(.orange)
                        }
                        if waits(view) { Text("●").foregroundStyle(.orange) }
                        if let number = view.shortcutNumber(in: model.tabs) {
                            Text("⌘\(number)").foregroundStyle(.secondary)
                        }
                    }
                    .padding(.horizontal, 10).padding(.vertical, 4)
                    .background(selection == view ? Color.primary.opacity(0.1) : .clear, in: Capsule())
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selection == view ? .isSelected : [])
            }
        }
        .padding(3)
    }
}
