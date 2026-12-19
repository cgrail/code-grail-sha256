import AppKit
import SwiftUI
import WorkspaceCore

/// The page of a git project: its worktrees, the open pull requests without a worktree, and the history
/// of the main checkout. It starts no container.
struct ProjectPage: View {
    @Environment(AppModel.self) private var model
    let project: Project
    @State private var commits: [Commit] = []
    @State private var historyMessage: String?
    @State private var pullRequests: [PullRequest] = []
    @State private var shownPullRequests = 3
    @State private var hasMorePullRequests = false
    @State private var checkingOut: PullRequest.ID?
    @State private var pullRequestMessage: String?

    private var branches: [String?] { ([project.mainCheckout] + project.worktrees).map(\.branch) }

    var body: some View {
        CardPage {
            VStack(alignment: .leading, spacing: 14) {
                Text(project.name).font(.largeTitle.weight(.bold))
                HStack(spacing: 6) {
                    Image(systemName: "folder")
                    Text(project.path).lineLimit(1).truncationMode(.middle).textSelection(.enabled).help(project.path)
                    CopyButton(text: project.path)
                }
                .font(.body.monospaced())
                .foregroundStyle(.secondary)
                HStack {
                    ForEach(NewWorktreeMode.allCases) { mode in
                        Button(mode.menuTitle) {
                            model.newWorktreeRequest = NewWorktreeRequest(projectPath: project.path, mode: mode)
                        }
                    }
                }
                .controlSize(.large)
            }
            .card(padding: 24)
            worktreesCard
            if !pullRequests.isEmpty {
                pullRequestCard
            }
            // Show All would select the main checkout and start its container, so the card grows in place.
            HistoryCard(branch: project.mainCheckout.branch, commits: commits, message: historyMessage)
        }
        .readsHistory(of: project.path, runner: model.runner, into: $commits, message: $historyMessage)
        .task(id: "\(project.path) \(shownPullRequests) \(branches)") { await loadPullRequests() }
    }

    private var worktreesCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Worktrees").font(.title3.weight(.semibold))
            ForEach(Array(([project.mainCheckout] + project.worktrees).enumerated()), id: \.element.id) { index, target in
                if index > 0 { Divider() }
                HStack(spacing: 12) {
                    icon(target.kind == .mainCheckout ? "folder" : "arrow.triangle.branch", color: .accentColor)
                    Text(target.name).fontWeight(.medium).lineLimit(1)
                    Text(target.branch ?? "detached").chip(.accentColor)
                    if let sync = model.branchSyncs[target.path], !sync.label.isEmpty {
                        Text(sync.label).monospacedDigit().chip()
                    }
                    Spacer()
                    Button("Open") { model.selectedPath = target.path }
                }
            }
        }
        .card()
    }

    private var pullRequestCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Pull Requests").font(.title3.weight(.semibold))
                Spacer()
                if hasMorePullRequests {
                    Button("Load More") { shownPullRequests += 10 }.buttonStyle(.borderless)
                }
            }
            ForEach(Array(pullRequests.enumerated()), id: \.element.id) { index, pullRequest in
                if index > 0 { Divider() }
                HStack(spacing: 12) {
                    icon("arrow.triangle.pull", color: .green)
                    VStack(alignment: .leading, spacing: 2) {
                        Button("#\(pullRequest.number) \(pullRequest.title)") { NSWorkspace.shared.open(pullRequest.url) }
                            .buttonStyle(.link)
                            .lineLimit(1)
                        Text(pullRequest.author.login + " · " + pullRequest.headRefName).font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text(Age.text(of: pullRequest.createdAt)).font(.caption).foregroundStyle(.secondary)
                    if checkingOut == pullRequest.id {
                        ProgressView().controlSize(.small)
                    } else {
                        Button("Check Out") { checkOut(pullRequest) }
                            .disabled(checkingOut != nil)
                            .help("Fetch the pull request to the branch \(GitSync.pullRequestBranch(pullRequest.number)) and open it in a new worktree")
                    }
                }
            }
            if let pullRequestMessage {
                Text(pullRequestMessage).foregroundStyle(.red).textSelection(.enabled)
            }
        }
        .card()
    }

    /// An icon in a small tinted square, like the icons of the network card.
    private func icon(_ systemImage: String, color: Color) -> some View {
        Image(systemName: systemImage)
            .foregroundStyle(color)
            .frame(width: 30, height: 30)
            .background(color.opacity(0.1), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    /// The newest open pull requests without a worktree. At most one per worktree drops out,
    /// so asking for that many more fills the list.
    private func loadPullRequests() async {
        let limit = shownPullRequests + branches.count
        let all = await HomeFeed(runner: model.runner).openPullRequests(of: project.path, limit: limit)
        pullRequests = Array(HomeFeed.notCheckedOut(all, branches: branches).prefix(shownPullRequests))
        hasMorePullRequests = all.count == limit
    }

    private func checkOut(_ pullRequest: PullRequest) {
        checkingOut = pullRequest.id
        pullRequestMessage = nil
        Task {
            do {
                try await model.createPullRequestWorktree(project: project, number: pullRequest.number)
            } catch {
                pullRequestMessage = error.localizedDescription
            }
            checkingOut = nil
        }
    }
}
