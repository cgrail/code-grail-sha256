import AppKit
import SwiftUI
import WorkspaceCore

/// The start page: the newest branches and pull requests of all projects, the newest GitHub projects that are
/// not cloned, and the last commits of each project.
struct HomeView: View {
    @Environment(\.theme) private var theme
    @Environment(AppModel.self) private var model
    @State private var commits: [String: [Commit]] = [:]
    @State private var changes: [RecentChange] = []
    @State private var repositories: [GitHubRepository] = []
    /// `false` until the first answer of GitHub, so the card shows "Loading…".
    @State private var repositoriesLoaded = false
    @State private var cloningID: GitHubRepository.ID?
    @State private var cloneMessage: String?
    @State private var isRefreshing = false
    /// Counts the clicks on Refresh, so that the page reads its lists again.
    @State private var reloads = 0

    var body: some View {
        let projects = model.snapshot?.projects ?? []
        let gitHubProjects = model.workspaceRootPath.map {
            GitHubProjects.newest(repositories, notIn: projects.map(\.path), rootPath: $0)
        } ?? []
        TimelineView(.periodic(from: .now, by: 30)) { context in
            CardPage {
                header
                Grid(horizontalSpacing: 20, verticalSpacing: 20) {
                    GridRow {
                        recentCard(now: context.date)
                        // The card shows before GitHub answers, so the page does not jump when the list comes.
                        if model.workspaceRootPath != nil {
                            gitHubCard(gitHubProjects, now: context.date).frame(width: 400)
                        }
                    }
                }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 360), spacing: 20)], spacing: 20) {
                    ForEach(projects) { projectCard($0, now: context.date) }
                }
                if !projects.isEmpty {
                    DiskSpaceCard(projects: projects, showsUnused: true)
                }
            }
        }
        .task(id: projects.map(\.path) + [String(reloads)]) {
            while !Task.isCancelled {
                let feed = HomeFeed(runner: model.runner)
                var all: [RecentChange] = []
                for project in projects {
                    commits[project.path] = await feed.commits(of: project.path)
                    all += await feed.branches(of: project.path) + feed.pullRequests(of: project.path)
                }
                changes = HomeFeed.newest(all)
                // Without the GitHub CLI or its sign-in, the page has no GitHub projects.
                repositories = (try? await model.gitHub.recentRepositories()) ?? []
                repositoriesLoaded = true
                // Each project asks GitHub for its pull requests, so read less often than the history.
                try? await Task.sleep(for: .seconds(120))
            }
        }
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 16) {
            PageIcon(systemImage: "house")
            VStack(alignment: .leading, spacing: 8) {
                Text("Home").font(.largeTitle.weight(.bold))
                Text("Refresh fetches all projects, and moves each branch without own commits forward to its upstream branch.")
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 16)
            if isRefreshing { ProgressView().controlSize(.small).padding(.top, 8) }
            Button("Refresh", systemImage: "arrow.clockwise") {
                isRefreshing = true
                Task {
                    await model.fetchAll(updatesBranches: true)
                    reloads += 1
                    isRefreshing = false
                }
            }
            .disabled(isRefreshing)
            .buttonBorderShape(.capsule)
            .controlSize(.large)
        }
        .padding(.horizontal, 4)
        .padding(.bottom, 8)
    }

    private func recentCard(now: Date) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            CardHeader("Recent branches and pull requests", systemImage: "clock") { EmptyView() }
            if changes.isEmpty {
                Text("No branches or pull requests yet.").foregroundStyle(.secondary)
            }
            ForEach(Array(changes.enumerated()), id: \.element.id) { index, change in
                if index > 0 { Divider() }
                HStack(spacing: 12) {
                    changeLabel(change)
                    Spacer()
                    Text(Age.text(of: change.date, now: now)).foregroundStyle(.secondary)
                }
            }
        }
        .card()
    }

    /// The newest GitHub projects that the account made or worked on, and that are not cloned.
    private func gitHubCard(_ shown: [GitHubRepository], now: Date) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            CardHeader("Projects on GitHub", systemImage: "icloud.and.arrow.down") { EmptyView() }
            if shown.isEmpty {
                Text(repositoriesLoaded ? "No projects to clone. The app reads them with the GitHub CLI." : "Loading…")
                    .foregroundStyle(.secondary)
            }
            ForEach(Array(shown.enumerated()), id: \.element.id) { index, repository in
                if index > 0 { Divider() }
                HStack(spacing: 12) {
                    IconBadge(systemImage: repository.isPrivate ? "lock" : "book.closed", color: .secondary)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(repository.nameWithOwner).fontWeight(.medium).lineLimit(1)
                        Text(cloningID == repository.id ? model.cloneLog.lastLine : repository.description ?? "")
                            .foregroundStyle(.secondary).lineLimit(1)
                        if let pushedAt = repository.pushedAt {
                            Text(Age.text(of: pushedAt, now: now)).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                    if cloningID == repository.id {
                        ProgressView().controlSize(.small)
                    } else {
                        Button("Clone") { clone(repository) }
                            .disabled(cloningID != nil)
                            .help("Clone the project into the workspace folder and open it")
                    }
                }
            }
            if let cloneMessage {
                Text(cloneMessage).foregroundStyle(theme.danger).textSelection(.enabled)
            }
        }
        .card()
    }

    /// The last commits of the main branch of a project.
    private func projectCard(_ project: Project, now: Date) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            CardHeader(project.name, systemImage: "folder") {
                Button("Open") { model.selectedPath = WorkspaceSnapshot.selection(ofProject: project.path) }
                    .buttonStyle(.link)
                    .help("Show the page of the project")
            }
            let projectCommits = commits[project.path] ?? []
            if projectCommits.isEmpty {
                Text("No commits yet.").foregroundStyle(.secondary)
            }
            ForEach(Array(projectCommits.enumerated()), id: \.element.id) { index, commit in
                if index > 0 { Divider() }
                VStack(alignment: .leading, spacing: 2) {
                    Text(commit.subject).fontWeight(.medium).lineLimit(1)
                    Text(commit.author + " · " + Age.text(of: commit.date, now: now)).foregroundStyle(.secondary)
                }
                .commitMenu(commit)
            }
        }
        .card()
    }

    private func clone(_ repository: GitHubRepository) {
        cloningID = repository.id
        cloneMessage = nil
        Task {
            do {
                try await model.cloneProject(repository)
            } catch {
                cloneMessage = error.localizedDescription
            }
            cloningID = nil
        }
    }

    @ViewBuilder
    private func changeLabel(_ change: RecentChange) -> some View {
        let project = (change.projectPath as NSString).lastPathComponent
        switch change.kind {
        case .branch:
            IconBadge(systemImage: "arrow.triangle.branch", color: theme.accent)
            VStack(alignment: .leading, spacing: 2) {
                Text(change.title).fontWeight(.medium).lineLimit(1)
                Text(project).foregroundStyle(.secondary)
            }
        case .pullRequest(let number, let url):
            IconBadge(systemImage: "arrow.triangle.pull", color: theme.success)
            VStack(alignment: .leading, spacing: 2) {
                Button("#\(number) \(change.title)") { NSWorkspace.shared.open(url) }
                    .buttonStyle(.link)
                    .lineLimit(1)
                Text(project).foregroundStyle(.secondary)
            }
        }
    }
}
