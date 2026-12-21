import SwiftUI
import WorkspaceCore

/// **Push** for the branch of `target`, in the look of the push button of GitHub Desktop:
/// an arrow, the title with a line under it, and a badge with the number of commits that the remote does not have.
/// It does not show when the branch has nothing to push.
struct PushButton: View {
    @Environment(AppModel.self) private var model
    let target: EditorTarget
    /// Fills the width of its pane, with the badge at the right edge.
    var fillsWidth = false
    @State private var isPushing = false

    var body: some View {
        let sync = model.branchSyncs[target.path]
        if let detail = BranchSync.pushDetail(sync) {
            Button {
                isPushing = true
                Task {
                    await model.push(target)
                    isPushing = false
                }
            } label: {
                HStack(spacing: 12) {
                    if isPushing {
                        ProgressView().controlSize(.small).frame(width: 20)
                    } else {
                        Image(systemName: "arrow.up").font(.title3.weight(.semibold)).frame(width: 20)
                    }
                    VStack(alignment: .leading, spacing: 1) {
                        Text(isPushing ? "Pushing…" : "Push").font(.headline)
                        Text(detail).font(.caption).foregroundStyle(.secondary)
                    }
                    if fillsWidth { Spacer(minLength: 0) }
                    if let sync {
                        Text("\(sync.ahead) ↑")
                            .font(.caption.weight(.semibold).monospacedDigit())
                            .padding(.horizontal, 8).padding(.vertical, 2)
                            .background(.tint.opacity(0.18), in: Capsule())
                            .padding(.leading, 4)
                    }
                }
                .padding(.horizontal, 14).padding(.vertical, 8)
                .frame(maxWidth: fillsWidth ? .infinity : nil)
                .background(.tint.opacity(0.1), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(.tint.opacity(0.35)))
                .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            .buttonStyle(.plain)
            .disabled(isPushing)
            .help(sync == nil
                  ? "Push the branch to origin. The remote does not have it yet."
                  : "Push the commits of the branch to its upstream branch")
        }
    }
}
