import SwiftUI
import WorkspaceCore

/// What the new worktree checks out.
enum NewWorktreeMode: String, CaseIterable, Identifiable {
    case newBranch = "New Branch"
    case existingBranch = "Existing Branch"
    case pullRequest = "Pull Request"

    var id: Self { self }

    var menuTitle: String {
        switch self {
        case .newBranch: return "New Branch…"
        case .existingBranch: return "Check Out Branch…"
        case .pullRequest: return "Check Out Pull Request…"
        }
    }

    var systemImage: String {
        switch self {
        case .newBranch: return "plus"
        case .existingBranch: return "arrow.triangle.branch"
        case .pullRequest: return "arrow.triangle.pull"
        }
    }

    /// The line under the button in the header of the project page.
    var detail: String {
        switch self {
        case .newBranch: return "Start a branch in a new worktree"
        case .existingBranch: return "Open a branch in a new worktree"
        case .pullRequest: return "Open a pull request in a new worktree"
        }
    }
}

/// Opens **New Worktree** for one project.
struct NewWorktreeRequest: Identifiable {
    let projectPath: String
    let mode: NewWorktreeMode
    var id: String { projectPath + mode.rawValue }
}

/// **New Worktree**, a sub view: a new branch, a branch or a pull request of a project in a new worktree, and its sandbox.
struct NewWorktreeView: View {
    @Environment(\.theme) private var theme
    @Environment(AppModel.self) private var model

    @State private var projectPath: String
    @State private var mode: NewWorktreeMode
    @State private var branch = ""
    @State private var baseRef = "main"
    @State private var pullRequest = ""
    @State private var branches: [String] = []
    /// Where the new worktree runs. `nil` until the user selects it: the runtime of the project.
    @State private var runtime: FolderRuntime?
    @State private var isWorking = false
    @State private var message: String?

    init(projectPath: String, mode: NewWorktreeMode) {
        _projectPath = State(initialValue: projectPath)
        _mode = State(initialValue: mode)
    }

    private var projects: [Project] { model.snapshot?.projects ?? [] }
    private var project: Project? { projects.first { $0.path == projectPath } }
    private var pullRequestNumber: Int? { Int(pullRequest.trimmingCharacters(in: .whitespaces)).flatMap { $0 > 0 ? $0 : nil } }
    private var nameError: WorktreePlanError? {
        mode == .newBranch ? WorktreePlanner.newBranchError(branch, existing: branches) : nil
    }
    private var branchForFolder: String {
        mode == .pullRequest ? pullRequestNumber.map(GitSync.pullRequestBranch) ?? "" : branch
    }

    var body: some View {
        GeometryReader { geometry in
            Form {
                Section {
                    Picker("Project", selection: $projectPath) {
                        ForEach(projects) { project in
                            Text(project.name).tag(project.path)
                        }
                    }
                    Picker("Check Out", selection: $mode) {
                        ForEach(model.newWorktreeModes(projectPath: projectPath)) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    switch mode {
                    case .newBranch:
                        TextField("Branch", text: $branch, prompt: Text("feature1"))
                        TextField("Start from", text: $baseRef, prompt: Text("main"))
                    case .existingBranch:
                        Picker("Branch", selection: $branch) {
                            Text("Select a branch").tag("")
                            ForEach(branches, id: \.self) { Text($0).tag($0) }
                        }
                    case .pullRequest:
                        Picker("Pull request", selection: Binding(get: { pullRequestNumber },
                                                                  set: { pullRequest = $0.map(String.init) ?? "" })) {
                            Text("Select a pull request").tag(Int?.none)
                            ForEach(model.openPullRequests[projectPath] ?? []) { Text("#\($0.number) \($0.title)").tag(Optional($0.number)) }
                        }
                        TextField("Pull request number", text: $pullRequest, prompt: Text("12"))
                    }
                    if let project, !branchForFolder.isEmpty {
                        LabeledContent("Folder") {
                            Text("worktrees/" + WorktreePlanner.folderName(project: project.name, branch: branchForFolder))
                                .foregroundStyle(.secondary)
                        }
                    }
                    if let message = nameError?.localizedDescription ?? message {
                        Text(message).foregroundStyle(theme.danger).font(.callout)
                    }
                } header: {
                    Text("New Worktree").font(.title2.weight(.semibold))
                }
                Section {
                    let projectRuntime = model.settings.runtime(projectPath: projectPath)
                    SandboxOptions(projectPath: projectPath, selected: runtime ?? projectRuntime, projectRuntime: projectRuntime) { runtime = $0 }
                } header: {
                    Text("Sandbox")
                    Text("Where VS Code, the terminal and the agents of the new worktree run. Change it later in its Overview.")
                } footer: {
                    HStack {
                        Spacer()
                        if isWorking { ProgressView().controlSize(.small) }
                        Button("Create") { create() }
                            .keyboardShortcut(.defaultAction)
                            .disabled(project == nil || branchForFolder.isEmpty || nameError != nil || isWorking)
                    }
                }
            }
            .formStyle(.grouped)
            // The form fills the page, so the scroll bar is at its edge. The margins keep the rows 1000 points wide.
            .contentMargins(.horizontal, max(0, (geometry.size.width - 1000) / 2), for: .scrollContent)
        }
        .background(theme.page)
        .onAppear {
            if project == nil, let first = projects.first { projectPath = first.path }
        }
        .task(id: projectPath) {
            await model.loadPullRequests(of: projectPath)
            // A project without open pull requests has no Pull Request mode.
            if !model.newWorktreeModes(projectPath: projectPath).contains(mode) { mode = .newBranch }
            await loadBranches()
        }
        .onChange(of: mode) { branch = "" }
        .onChange(of: projectPath) { runtime = nil }
    }

    /// Shows the known branches at once, then fetches and shows the new remote branches too.
    private func loadBranches() async {
        guard let project else { return }
        branches = await model.branches(of: project)
        try? await model.gitSync.fetch(projectPath: project.path)
        branches = await model.branches(of: project)
    }

    private func create() {
        guard let project else { return }
        isWorking = true
        message = nil
        Task {
            do {
                switch mode {
                case .newBranch:
                    try await model.createWorktree(project: project, branch: branch, createBranch: true, baseRef: baseRef, runtime: runtime)
                case .existingBranch:
                    try await model.createWorktree(project: project, branch: branch, createBranch: false, baseRef: nil, runtime: runtime)
                case .pullRequest:
                    guard let number = pullRequestNumber else { break }
                    try await model.createPullRequestWorktree(project: project, number: number, runtime: runtime)
                }
            } catch {
                message = error.localizedDescription
            }
            isWorking = false
        }
    }
}
