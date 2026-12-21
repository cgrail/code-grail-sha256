import SwiftUI
import WorkspaceCore

/// **Clone from GitHub**, a sub view: lists the GitHub repositories of the `gh` sign-in and clones one into the workspace folder.
/// From a link or from **Home**, it shows only that repository. The options of the new project are above **Clone**.
struct CloneProjectView: View {
    @Environment(\.theme) private var theme
    @Environment(AppModel.self) private var model

    @State private var owners: [GitHubOwner] = []
    @State private var owner = ""
    @State private var repositories: [GitHubRepository] = []
    @State private var query = ""
    @State private var selection: GitHubRepository.ID?
    @State private var isLoading = false
    @State private var isCloning = false
    @State private var cloneStartedAt: Date?
    @AppStorage("showsStartLog") private var showsLog = false
    @State private var message: String?
    /// The folder of a clone that failed because git-lfs is missing.
    @State private var gitLFSClonePath: String?
    @State private var showsGitLFSInstall = false
    @State private var options = AppSettings.defaults.cloneOptions
    /// The width of the controls. The list fills the page, so its scroll bar is at the window edge.
    private let width: CGFloat = 680

    private var shown: [GitHubRepository] {
        let notCloned = model.workspaceRootPath.map {
            GitHubProjects.notCloned(repositories, projectPaths: model.snapshot?.projects.map(\.path) ?? [], rootPath: $0)
        } ?? repositories
        return GitHubProjects.filter(notCloned, matching: query)
    }
    private var selected: GitHubRepository? { model.pendingClone ?? repositories.first { $0.id == selection } }

    var body: some View {
        GeometryReader { geometry in
            let margin = max(20, (geometry.size.width - width) / 2)
            VStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Clone from GitHub").font(.title2.weight(.semibold))
                    if let linked = model.pendingClone {
                        row(linked)
                    } else {
                        HStack {
                            Picker("Owner", selection: $owner) {
                                ForEach(owners, id: \.login) { Text($0.title).tag($0.login) }
                            }
                            .disabled(owners.isEmpty)
                            TextField("Search", text: $query, prompt: Text("Name or description"))
                        }
                    }
                }
                .padding(.horizontal, margin)

                if model.pendingClone == nil { list(margin: margin) }
                footer.padding(.horizontal, margin)
                Spacer(minLength: 0)
            }
            .padding(.vertical, 20)
        }
        .background(theme.page)
        .onAppear { options = model.settings.cloneOptions }
        .task { if model.pendingClone == nil { await loadOwners() } }
        .task(id: owner) { await loadRepositories() }
    }

    private func list(margin: CGFloat) -> some View {
        List(shown, selection: $selection) { repository in
            row(repository).tag(repository.id)
        }
        .contentMargins(.horizontal, margin - 10, for: .scrollContent)
        .overlay {
            if isLoading {
                ProgressView()
            } else if shown.isEmpty && message == nil {
                Text("No repositories").foregroundStyle(.secondary)
            }
        }
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let selected, let root = model.workspaceRootPath {
                LabeledContent("Folder") {
                    Text(GitHubProjects.clonePath(for: selected, rootPath: root)).foregroundStyle(.secondary)
                }
            }
            CloneOptionsForm(options: $options)
                .disabled(isCloning)
            if let cloneStartedAt {
                cloneProgress(startedAt: cloneStartedAt)
            }
            if let message {
                Text(message).foregroundStyle(theme.danger).font(.callout).textSelection(.enabled)
            }
            if let gitLFSClonePath {
                if showsGitLFSInstall {
                    CommandTerminalBox(title: "Install Git LFS",
                                       message: "The terminal runs \"brew install git-lfs\" on your Mac, then checks out the files in \(gitLFSClonePath).",
                                       command: TerminalCommand.installGitLFS(checkingOut: gitLFSClonePath)) {
                        Task { await model.selectClonedProject(at: gitLFSClonePath) }
                    }
                } else {
                    Button("Install Git LFS…") { showsGitLFSInstall = true }
                }
            }
            HStack {
                Spacer()
                Button(isCloning ? "Cloning…" : "Clone") { clone() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(selected == nil || isCloning)
            }
        }
    }

    /// The last line of git, which holds the percent, the time since the start and the log.
    private func cloneProgress(startedAt: Date) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                if isCloning {
                    ProgressView().controlSize(.small)
                }
                Text(model.cloneLog.lastLine.isEmpty ? "Starting the clone…" : model.cloneLog.lastLine)
                    .lineLimit(1).truncationMode(.middle)
                Spacer()
                if isCloning {
                    TimelineView(.periodic(from: startedAt, by: 1)) { context in
                        Text(StartLog.elapsedText(seconds: context.date.timeIntervalSince(startedAt)))
                            .monospacedDigit().foregroundStyle(.secondary)
                    }
                }
            }
            LogControls(log: model.cloneLog.text, showsLog: $showsLog)
            if showsLog, let path = model.cloneLogPath {
                LogTerminal(path: path, height: 160)
            }
        }
        .font(.callout)
    }

    private func row(_ repository: GitHubRepository) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                Text(repository.nameWithOwner)
                if repository.isPrivate {
                    Image(systemName: "lock").foregroundStyle(.secondary).help("Private repository")
                }
                if repository.isArchived {
                    Text("archived").font(.caption).foregroundStyle(.secondary)
                }
            }
            if let description = repository.description, !description.isEmpty {
                Text(description).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
        }
    }

    private func loadOwners() async {
        isLoading = true
        defer { isLoading = false }
        do {
            owners = try await model.gitHub.owners()
            if owner.isEmpty, let first = owners.first { owner = first.login }
        } catch {
            message = error.localizedDescription
        }
    }

    private func loadRepositories() async {
        guard !owner.isEmpty else { return }
        isLoading = true
        defer { isLoading = false }
        message = nil
        selection = nil
        do {
            repositories = try await model.gitHub.repositories(owner: owner)
        } catch {
            repositories = []
            message = error.localizedDescription
        }
    }

    private func clone() {
        guard let selected else { return }
        isCloning = true
        cloneStartedAt = .now
        message = nil
        gitLFSClonePath = nil
        Task {
            do {
                try await model.cloneProject(selected, options: options)
            } catch {
                message = error.localizedDescription
                if case .gitLFSMissing(let path) = error as? GitHubProjectsError { gitLFSClonePath = path }
            }
            isCloning = false
        }
    }
}
