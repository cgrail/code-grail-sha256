import SwiftUI
import WorkspaceCore

/// **Push** for the branch of `target`, with a badge with the number of commits that the remote does not have.
/// It does not show when the branch has nothing to push.
struct PushButton: View {
    @Environment(AppModel.self) private var model
    let target: EditorTarget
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
                ActionCardLabel(systemImage: "arrow.up", title: isPushing ? "Pushing…" : "Push", detail: detail,
                                badge: sync.map { "\($0.ahead) ↑" }, isBusy: isPushing)
            }
            .buttonStyle(.plain)
            .actionCard()
            .disabled(isPushing)
            .help(sync == nil
                  ? "Push the branch to origin. The remote does not have it yet."
                  : "Push the commits of the branch to its upstream branch")
        }
    }
}
