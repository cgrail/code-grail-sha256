import SwiftUI
import WorkspaceCore

/// **Push** for the branch of `target`, with the number of commits that the remote does not have.
/// It does not show when the branch has nothing to push.
struct PushButton: View {
    @Environment(AppModel.self) private var model
    let target: EditorTarget
    @State private var isPushing = false

    var body: some View {
        if let title = BranchSync.pushTitle(model.branchSyncs[target.path]) {
            Button(title, systemImage: "arrow.up.circle") {
                isPushing = true
                Task {
                    await model.push(target)
                    isPushing = false
                }
            }
            .disabled(isPushing)
            .help(model.branchSyncs[target.path] == nil
                  ? "Push the branch to origin. The remote does not have it yet."
                  : "Push the commits of the branch to its upstream branch")
        }
    }
}
