import SwiftUI
import WorkspaceCore

/// The local branches of a project. A branch without a worktree can be reset to the main branch or deleted.
struct BranchesCard: View {
    @Environment(\.theme) private var theme
    @Environment(AppModel.self) private var model
    let project: Project
    @State private var branches: [LocalBranch] = []
    @State private var reloads = 0
    /// The change that the confirmation dialog asks for.
    @State private var request: Change?
    @State private var message: String?

    private enum Change {
        case reset(String, to: String)
        case delete(String)
    }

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
            branches = (try? await GitBranches(runner: model.runner).list(projectPath: project.path)) ?? []
        }
        .confirmationDialog(request.map(title) ?? "", isPresented: Binding(get: { request != nil }, set: { if !$0 { request = nil } })) {
            if let request {
                Button(buttonTitle(request), role: .destructive) { run(request) }
            }
        } message: {
            Text("The commits that only this branch has get lost.")
        }
    }

    private func row(_ branch: LocalBranch) -> some View {
        HStack(spacing: 12) {
            Text(branch.name).chip(theme.accent)
            Text(branch.subject).lineLimit(1).foregroundStyle(.secondary)
            Spacer()
            Text(Age.text(of: branch.date)).font(.caption).foregroundStyle(.secondary)
            if let target = targets.first(where: { $0.branch == branch.name }) {
                // Git refuses to change a branch that a folder has checked out.
                Button("Open") { model.selectedPath = target.path }
                    .help("Show the folder \(target.name), which has this branch checked out")
            } else {
                Menu("Actions") {
                    if let mainBranch {
                        Button("Reset to \(mainBranch)…") { request = .reset(branch.name, to: mainBranch) }
                    }
                    Button("Delete…") { request = .delete(branch.name) }
                }
                .fixedSize()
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
