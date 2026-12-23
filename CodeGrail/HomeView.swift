import AppKit
import SwiftUI
import WorkspaceCore

/// The start page: the newest GitHub projects that are not cloned, the last commits of each project,
/// and the newest branches and pull requests of all projects.
struct HomeView: View {
    @Environment(\.theme) private var theme
    @Environment(AppModel.self) private var model
    @State private var isRefreshing = false
    /// `true` while the page reads its lists. It shows the last ones until then.
    @State private var isLoading = false
    /// Counts the clicks on Refresh, so that the page reads its lists again.
    @State private var reloads = 0
    /// How many projects **Projects on GitHub** shows. **Show More** adds 10.
    @State private var shownGitHubProjects = 3

    var body: some View {
        let projects = model.snapshot?.projects ?? model.home.projects
        let gitHubProjects = model.workspaceRootPath.map {
            GitHubProjects.newest(model.home.repositories ?? [], notIn: model.clonedPaths, rootPath: $0, limit: .max)
        } ?? []
        TimelineView(.periodic(from: .now, by: 30)) { context in
            CardPage {
                header
                // The card shows before GitHub answers, so the page does not jump when the list comes.
                if model.workspaceRootPath != nil {
                    gitHubCard(gitHubProjects, now: context.date)
                    CloneAddressCard()
                }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 360), spacing: 20)], spacing: 20) {
                    ForEach(projects) { projectCard($0, now: context.date) }
                }
                if !model.home.changes.isEmpty {
                    recentCard(now: context.date)
                }
                if !projects.isEmpty {
                    DiskSpaceCard(projects: projects, showsUnused: true)
                }
            }
        }
        .task(id: projects.map(\.path) + [String(model.snapshot == nil), String(model.fetchCount), String(reloads)]) {
            // Before the first scan, the projects are the saved ones.
            guard model.snapshot != nil else { return }
            while !Task.isCancelled {
                isLoading = true
                var content = await HomeFeed(runner: model.runner).content(of: projects, old: model.home)
                // A canceled load has no full lists.
                guard !Task.isCancelled else { return }
                // The Disk Space card can write its new sizes during the load.
                content.disk = model.home.disk
                model.home = content
                isLoading = false
                // Each project asks GitHub for its pull requests, so read less often than the history.
                try? await Task.sleep(for: .seconds(120))
            }
        }
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 16) {
            PageIcon(systemImage: "house")
            Text("Home").font(.largeTitle.weight(.bold))
            Spacer()
            ActionCardButton(systemImage: "arrow.clockwise", title: isRefreshing || isLoading ? "Refreshing…" : "Refresh",
                             detail: "Fetch all projects, and update the branches without own commits",
                             isBusy: isRefreshing || isLoading) {
                isRefreshing = true
                Task {
                    await model.fetchAll(updatesBranches: true)
                    reloads += 1
                    isRefreshing = false
                }
            }
            .frame(maxWidth: 400)
        }
        .padding(.horizontal, 4)
        .padding(.bottom, 8)
    }

    private func recentCard(now: Date) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            CardHeader("Recent branches and pull requests", systemImage: "clock") { EmptyView() }
            ForEach(Array(model.home.changes.enumerated()), id: \.element.id) { index, change in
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
    private func gitHubCard(_ all: [GitHubRepository], now: Date) -> some View {
        let shown = all.prefix(shownGitHubProjects)
        return VStack(alignment: .leading, spacing: 12) {
            CardHeader("Projects on GitHub", systemImage: "icloud.and.arrow.down") {
                HStack(spacing: 16) {
                    if all.count > shown.count {
                        Button("Show More") { shownGitHubProjects += 10 }
                    }
                    Button("Search…") { model.showsCloneProject = true }
                        .help("Search all your repositories and the ones of your organizations in Clone from GitHub")
                }
                .buttonStyle(.link)
            }
            if shown.isEmpty {
                Text(model.home.repositories != nil ? "No projects to clone. The app reads them with the GitHub CLI." : "Loading…")
                    .foregroundStyle(.secondary)
            }
            ForEach(Array(shown.enumerated()), id: \.element.id) { index, repository in
                if index > 0 { Divider() }
                HStack(spacing: 12) {
                    IconBadge(systemImage: repository.isPrivate ? "lock" : "book.closed", color: .secondary)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(repository.nameWithOwner).fontWeight(.medium).lineLimit(1)
                        Text(repository.description ?? "")
                            .foregroundStyle(.secondary).lineLimit(1)
                        if let pushedAt = repository.pushedAt {
                            Text(Age.text(of: pushedAt, now: now)).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                    Button("Clone…") { model.showClone(repository) }
                        .help("Show the options of the project, then clone it into the workspace folder")
                }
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
            let projectCommits = model.home.commits[project.path] ?? []
            if projectCommits.isEmpty {
                Text(model.home.commits[project.path] == nil ? "Loading…" : "No commits yet.").foregroundStyle(.secondary)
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
