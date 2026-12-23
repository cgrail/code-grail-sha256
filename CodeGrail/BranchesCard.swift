import SwiftUI
import WorkspaceCore

/// The local branches of a project. A click on a checked out branch shows its folder. A branch without a worktree
/// has a trash button, and a context menu that opens it in a new worktree, resets it to the main branch or deletes it.
struct BranchesCard: View {
    @Environment(\.theme) private var theme
    @Environment(AppModel.self) private var model
    let project: Project
    @State private var reloads = 0
    /// The change that the confirmation dialog asks for.
    @State private var request: Change?
    @State private var message: String?

    private enum Change {
        case reset(String, to: String)
        case delete(String)
    }

    private var branches: [LocalBranch] { model.overviews[project.path].branches }
    private var targets: [EditorTarget] { [project.mainCheckout] + project.worktrees }
    private var mainBranch: String? { project.mainCheckout.branch }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            CardHeader("Branches", systemImage: "arrow.triangle.branch", count: branches.count) { EmptyView() }
            ForEach(Array(branches.enumerated()), id: \.element.id) { index, branch in
                if index > 0 { Divider() }
                row(branch)
            }
            if let message {
                Text(message).foregroundStyle(theme.danger).textSelection(.enabled)
            }
        }
        .card()
        .task(id: targets.map { "\($0.path) \($0.branch ?? "")" } + [String(reloads)]) {
            let list = (try? await GitBranches(runner: model.runner).list(projectPath: project.path)) ?? []
            model.updateOverview(project.path) { $0.branches = list }
        }
        .confirmationDialog(request.map(title) ?? "", isPresented: Binding(get: { request != nil }, set: { if !$0 { request = nil } })) {
            if let request {
                Button(buttonTitle(request), role: .destructive) { run(request) }
            }
        } message: {
            Text("The commits that only this branch has get lost.")
        }
    }

    @ViewBuilder
    private func row(_ branch: LocalBranch) -> some View {
        let label = HStack(spacing: 12) {
            Text(branch.name).chip(theme.accent)
            Text(branch.subject).lineLimit(1).foregroundStyle(.secondary)
            Spacer()
            Text(Age.text(of: branch.date)).font(.caption).foregroundStyle(.secondary)
        }
        if let target = targets.first(where: { $0.branch == branch.name }) {
            // Git refuses to change a branch that a folder has checked out, so a click only shows the folder.
            Button { model.selectedPath = target.path } label: {
                HStack(spacing: 12) {
                    label
                    Image(systemName: "chevron.right").foregroundStyle(.tertiary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Show the folder \(target.name), which has this branch checked out")
        } else {
            HStack(spacing: 12) {
                label
                Button("Delete…", systemImage: "trash") { request = .delete(branch.name) }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
                    .help("Delete the branch \(branch.name)")
            }
            .contentShape(Rectangle())
            .contextMenu {
                Button("New Worktree") { openInWorktree(branch.name) }
                if let mainBranch {
                    Button("Reset to \(mainBranch)…") { request = .reset(branch.name, to: mainBranch) }
                }
                Divider()
                Button("Delete…") { request = .delete(branch.name) }
            }
        }
    }

    /// Checks out the branch in a new worktree and shows it.
    private func openInWorktree(_ branch: String) {
        message = nil
        Task {
            do {
                try await model.createWorktree(project: project, branch: branch, createBranch: false, baseRef: nil)
            } catch {
                message = error.localizedDescription
            }
        }
    }

    private func title(_ change: Change) -> String {
        switch change {
        case .reset(let branch, let target): return "Reset the branch \(branch) to \(target)?"
        case .delete(let branch): return "Delete the branch \(branch)?"
        }
    }

    private func buttonTitle(_ change: Change) -> String {
        if case .reset = change { return "Reset" }
        return "Delete"
    }

    private func run(_ change: Change) {
        message = nil
        Task {
            let git = GitBranches(runner: model.runner)
            do {
                switch change {
                case .reset(let branch, let target): try await git.reset(branch, to: target, projectPath: project.path)
                case .delete(let branch): try await git.delete(branch, projectPath: project.path)
                }
            } catch {
                message = error.localizedDescription
            }
            reloads += 1
        }
    }
}
