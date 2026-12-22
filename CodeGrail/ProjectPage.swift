import AppKit
import SwiftUI
import WorkspaceCore

/// The page of a git project: its worktrees, the open pull requests without a worktree, and the history
/// of the main checkout. It starts no container.
struct ProjectPage: View {
    @Environment(\.theme) private var theme
    @Environment(AppModel.self) private var model
    let project: Project
    @State private var gitHubURL: URL?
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
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .top, spacing: 16) {
                    PageIcon(systemImage: "folder")
                    VStack(alignment: .leading, spacing: 8) {
                        Text(project.name).font(.largeTitle.weight(.bold)).lineLimit(1)
                        FolderLine(path: project.path)
                        if let gitHubURL {
                            HStack(spacing: 6) {
                                Image(systemName: "globe").foregroundStyle(.secondary)
                                Link(gitHubURL.absoluteString.replacing("https://", with: ""), destination: gitHubURL)
                                    .lineLimit(1)
                                    .help("Open the project on GitHub in the browser")
                            }
                        }
                    }
                }
                HStack(spacing: 12) {
                    ForEach(model.newWorktreeModes(projectPath: project.path)) { mode in
                        ActionCardButton(systemImage: mode.systemImage, title: mode.menuTitle, detail: mode.detail) {
                            model.newWorktreeRequest = NewWorktreeRequest(projectPath: project.path, mode: mode)
                        }
                    }
                }
            }
            .padding(.horizontal, 4)
            .padding(.bottom, 8)
            worktreesCard
            BranchesCard(project: project)
            if !pullRequests.isEmpty {
                pullRequestCard
            }
            // Git of the project page, not of the main checkout: a selection of the main checkout starts its container.
            HistoryCard(branch: project.mainCheckout.branch, commits: commits, message: historyMessage, open: { hash in
                model.terminals.showProjectGit(path: project.path, commit: hash)
            }, showAll: {
                model.terminals.showProjectGit(path: project.path, commit: nil)
            })
            sandboxCard
            DiskSpaceCard(projects: [project])
        }
        .readsHistory(of: project.path, runner: model.runner, into: $commits, message: $historyMessage)
        .task(id: project.path) {
            gitHubURL = nil
            let url = await GitHubPage(runner: model.runner).url(in: project.path, branch: nil)
            if !Task.isCancelled { gitHubURL = url }
        }
        .task(id: "\(project.path) \(shownPullRequests) \(branches)") { await loadPullRequests() }
    }

    /// The **Sandbox** card in the overview of a folder has the network and the other settings, and the **Container** card the memory.
    private var sandboxCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            CardHeader("Default Sandbox for New Worktrees", systemImage: "lock.shield") { EmptyView() }
            Text("New Worktree selects this sandbox first. The folders that the project has now stay where they are.")
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            SandboxOptions(projectPath: project.path, selected: model.settings.runtime(projectPath: project.path)) {
                model.settings.setDefaultRuntime($0, for: project)
            }
        }
        .card()
    }

    private var worktreesCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            CardHeader("Worktrees", systemImage: "arrow.triangle.branch") { EmptyView() }
            ForEach(Array(([project.mainCheckout] + project.worktrees).enumerated()), id: \.element.id) { index, target in
                if index > 0 { Divider() }
                Button { model.selectedPath = target.path } label: {
                    HStack(spacing: 12) {
                        IconBadge(systemImage: target.kind == .mainCheckout ? "folder" : "arrow.triangle.branch", color: theme.accent)
                        Text(target.name).fontWeight(.medium).lineLimit(1)
                        Text(target.branch ?? "detached").chip(theme.accent)
                        if let sync = model.branchSyncs[target.path], !sync.label.isEmpty {
                            Text(sync.label).monospacedDigit().chip()
                        }
                        Spacer()
                        Image(systemName: "chevron.right").foregroundStyle(.tertiary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Show the folder \(target.name)")
            }
        }
        .card()
    }

    private var pullRequestCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            CardHeader("Pull Requests", systemImage: "arrow.triangle.pull") {
                if hasMorePullRequests {
                    Button("Load More") { shownPullRequests += 10 }.buttonStyle(.link)
                }
            }
            ForEach(Array(pullRequests.enumerated()), id: \.element.id) { index, pullRequest in
                if index > 0 { Divider() }
                HStack(spacing: 12) {
                    IconBadge(systemImage: "arrow.triangle.pull", color: theme.success)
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
                Text(pullRequestMessage).foregroundStyle(theme.danger).textSelection(.enabled)
            }
        }
        .card()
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
