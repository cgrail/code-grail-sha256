import AppKit
import SwiftUI
import WorkspaceCore

struct SidebarView: View {
    @Environment(\.theme) private var theme
    @Environment(AppModel.self) private var model
    @Binding var showsCloneProject: Bool
    @State private var worktreeToRemove: EditorTarget?
    @State private var projectToDelete: Project?
    @State private var groupToDelete: EditorTarget?
    @State private var filter = ""
    @FocusState private var listFocused: Bool

    var body: some View {
        @Bindable var model = model
        List(selection: $model.selectedPath) {
            // One flat ForEach, no Section per project and no row outside it: the list selects by the tag
            // ForEach gives each of its views, so a Section per project made every row of it select the same value.
            let items = rows(of: model.snapshot)
            ForEach(items, id: \.selection) { item in
                switch item {
                case .home: Label("Home", systemImage: "house").moveDisabled(true)
                case .project(let project): projectRow(project)
                case .clone(let clone): CloneRow(clone: clone).moveDisabled(true)
                case .groups:
                    Label("Groups", systemImage: "square.stack.3d.up").font(.headline).foregroundStyle(.primary)
                        .padding(.top, 8)
                        .selectionDisabled()
                        .moveDisabled(true)
                case .target(let target): row(target).moveDisabled(true)
                }
            }
            .onMove { source, destination in
                guard let source = source.first else { return }
                model.moveProject(rows: items.map(\.projectPath), from: source, to: destination)
            }
        }
        .listStyle(.sidebar)
        .focused($listFocused)
        .onChange(of: listFocused) { model.sidebarFocused = listFocused }
        .safeAreaInset(edge: .top) {
            HStack(spacing: 8) {
                FilterField(text: $filter, focusRequests: model.findRequests[.sidebar, default: 0])
                    .help("Show only the projects, folders and branches whose name has this text")
                Menu("Add") {
                    Button("Clone from GitHub…", systemImage: "arrow.down.circle") { showsCloneProject = true }
                        .disabled(model.workspaceRootPath == nil)
                        .help("Clone a GitHub repository into the workspace folder with the GitHub CLI")
                    Button("New Group…", systemImage: "square.stack.3d.up") { model.editedGroup = FolderGroup(name: "", paths: []) }
                        .disabled(model.snapshot?.projects.isEmpty ?? true)
                        .help("Open folders of different projects in one container, one VS Code window and one terminal")
                }
                .fixedSize()
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
        }
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 0) {
                Divider()
                bottomButtons
                    .buttonStyle(.borderless)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
            }
        }
        .confirmationDialog("Remove the worktree \(worktreeToRemove?.name ?? "")?",
                            isPresented: Binding(get: { worktreeToRemove != nil },
                                                 set: { if !$0 { worktreeToRemove = nil } })) {
            if changedFiles(of: worktreeToRemove) > 0 {
                Button("Remove Worktree and Changes", role: .destructive) {
                    if let target = worktreeToRemove {
                        Task { await model.removeWorktree(target, force: true) }
                    }
                }
            } else {
                Button("Remove Worktree", role: .destructive) {
                    if let target = worktreeToRemove {
                        Task { await model.removeWorktree(target) }
                    }
                }
            }
        } message: {
            let count = changedFiles(of: worktreeToRemove)
            Text(count > 0
                 ? "Git removes the folder and deletes \(count) changed files that are not committed. The branch stays."
                 : "Git removes the folder. Git refuses when the worktree has changes that are not committed. The branch stays.")
        }
        .confirmationDialog("Delete the project \(projectToDelete?.name ?? "")?",
                            isPresented: Binding(get: { projectToDelete != nil },
                                                 set: { if !$0 { projectToDelete = nil } })) {
            Button("Move to Trash", role: .destructive) {
                if let project = projectToDelete {
                    Task { await model.deleteProject(project) }
                }
            }
        } message: {
            Text("The app stops the editors of the project and moves the project folder and its \(projectToDelete?.worktrees.count ?? 0) worktrees to the Trash. Commits that are not pushed and changes that are not committed stay only in the Trash.")
        }
        .confirmationDialog("Delete the group \(groupToDelete?.name ?? "")?",
                            isPresented: Binding(get: { groupToDelete != nil },
                                                 set: { if !$0 { groupToDelete = nil } })) {
            Button("Delete Group", role: .destructive) {
                if let group = groupToDelete { Task { await model.deleteGroup(group) } }
            }
        } message: {
            Text("The app stops the editor of the group and moves the folder of the group with its links to the Trash. The folders of the projects stay.")
        }
    }

    /// **Terminal**, **Claude** and **Settings** on top of each other at the bottom of the sidebar.
    private var bottomButtons: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button { model.selectedPath = AppModel.workspaceTerminalSelection } label: {
                bottomLabel("Terminal", systemImage: "terminal")
                if model.terminals.asksForAttention(path: model.workspaceTerminalTarget.path) {
                    Image(systemName: "bell.badge.fill").foregroundStyle(theme.warning)
                }
            }
            .foregroundStyle(model.showsWorkspaceTerminal ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
            .help("Open shells on the Mac in the workspace folder. Installs run here too.")
            Button { model.showClaude() } label: {
                bottomLabel("Claude", systemImage: "sparkle")
            }
            .foregroundStyle(model.showsClaude ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
            .help("Ask Claude Code on the Mac in a chat or in a terminal. Ask Claude… opens it too.")
            Button { model.showSettings() } label: {
                bottomLabel("Settings", systemImage: "gearshape")
            }
            .foregroundStyle(model.showsSettings ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
            .help("Show the settings of the app (⌘,)")
        }
    }

    /// The symbols have different widths. One width for all aligns the names.
    private func bottomLabel(_ title: String, systemImage: String) -> some View {
        Label { Text(title) } icon: { Image(systemName: systemImage).frame(width: 20) }
    }

    private func changedFiles(of target: EditorTarget?) -> Int {
        target.flatMap { model.changedFileCounts[$0.path] } ?? 0
    }

    private enum SidebarItem {
        case home
        case project(Project)
        case clone(ProjectClone)
        /// The title over the groups, so that they do not look like folders of the last project.
        case groups
        case target(EditorTarget)

        /// The value of `AppModel.selectedPath` that selects this row.
        var selection: String {
            switch self {
            case .home: AppModel.homeSelection
            case .project(let project): WorkspaceSnapshot.selection(ofProject: project.path)
            case .clone(let clone): clone.id
            case .groups: "groups"
            case .target(let target): target.path
            }
        }

        /// The path of a project row, `nil` for the other rows.
        var projectPath: String? {
            if case .project(let project) = self { project.path } else { nil }
        }
    }

    private func rows(of snapshot: WorkspaceSnapshot?) -> [SidebarItem] {
        [.home] + (snapshot?.projects ?? []).flatMap { project in
            let targets = project.targets(matching: filter)
            return targets.isEmpty ? [] : [.project(project)] + targets.map(SidebarItem.target)
        } + model.clones.filter { filter.isEmpty || $0.repository.name.localizedCaseInsensitiveContains(filter) }.map(SidebarItem.clone)
            + groupRows(snapshot?.groups ?? [])
    }

    private func groupRows(_ groups: [EditorTarget]) -> [SidebarItem] {
        let shown = groups.filter { filter.isEmpty || $0.name.localizedCaseInsensitiveContains(filter) }
        return shown.isEmpty ? [] : [.groups] + shown.map(SidebarItem.target)
    }

    /// The project itself: its page shows the history and starts no container.
    private func projectRow(_ project: Project) -> some View {
        HStack {
            Image(systemName: "book.closed").foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 1) {
                Text(project.name).font(.headline).lineLimit(1)
                if let context = model.context(of: project) {
                    Text(context).font(.caption).foregroundStyle(.secondary).lineLimit(1).help(context)
                }
            }
            Spacer()
            Menu {
                projectMenu(project)
            } label: {
                Image(systemName: "ellipsis.circle")
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .help("Add a worktree or delete the project")
        }
        .padding(.top, 8)
        .tag(WorkspaceSnapshot.selection(ofProject: project.path) as String?)
        .contextMenu { projectMenu(project) }
    }

    @ViewBuilder
    private func projectMenu(_ project: Project) -> some View {
        ForEach(model.newWorktreeModes(projectPath: project.path)) { mode in
            Button(mode.menuTitle) { model.newWorktreeRequest = NewWorktreeRequest(projectPath: project.path, mode: mode) }
        }
        Divider()
        Button("Delete Project…", role: .destructive) { projectToDelete = project }
    }

    private func row(_ target: EditorTarget) -> some View {
        HStack(spacing: 6) {
            Spacer().frame(width: 10)
            Image(systemName: icon(of: target))
                .foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 1) {
                Text(target.kind == .mainCheckout ? "\(target.name) (main checkout)" : target.name)
                    .lineLimit(1)
                if let branch = target.branch {
                    HStack(spacing: 4) {
                        Text(branch).lineLimit(1)
                        if let sync = model.branchSyncs[target.path], !sync.label.isEmpty {
                            Text(sync.label).monospacedDigit()
                                .help("\(sync.behind) commits behind and \(sync.ahead) commits ahead of the upstream branch")
                        }
                    }
                    .font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer()
            if let count = model.changedFileCounts[target.path], let badge = WorkingChanges.badge(count: count) {
                Text(badge).font(.caption.weight(.medium)).monospacedDigit()
                    .padding(.horizontal, 6).padding(.vertical, 1)
                    .background(.secondary.opacity(0.15), in: Capsule())
                    .help("\(count) changed files are not committed")
            }
            if model.terminals.asksForAttention(path: target.path) || model.editorAttention.contains(target.path) {
                Image(systemName: "bell.badge.fill").foregroundStyle(theme.warning)
                    .help("Claude Code or another program in the terminal or VS Code waits for you")
            }
            statusDot(for: target)
        }
        .tag(target.path as String?)
        .contextMenu {
            if model.sessions[target.path] != nil {
                Button("Restart Editor") { model.restartEditor(for: target) }
                Button("Stop Editor") { Task { await model.stopEditor(for: target) } }
            }
            if target.branch != nil {
                Button("Update Branch") { Task { await model.update(target) } }
                    .disabled((model.branchSyncs[target.path]?.behind ?? 0) == 0)
            }
            Button("Show in Finder") {
                NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: target.path)])
            }
            if target.kind == .worktree {
                Divider()
                Button("Remove Worktree…", role: .destructive) { worktreeToRemove = target }
            }
            if target.kind == .group {
                Button("Edit Group…") { model.editGroup(target) }
                Divider()
                Button("Delete Group…", role: .destructive) { groupToDelete = target }
            }
        }
    }

    private func icon(of target: EditorTarget) -> String {
        switch target.kind {
        case .mainCheckout: "folder"
        case .worktree: "arrow.triangle.branch"
        case .group: "square.stack.3d.up"
        }
    }

    @ViewBuilder
    private func statusDot(for target: EditorTarget) -> some View {
        switch model.sessions[target.path]?.state {
        case .starting:
            ProgressView().controlSize(.mini).help("Editor is starting")
        case .failed, .missingContainerTool, .missingTart, .macFirewallBlocks:
            Circle().fill(theme.danger).frame(width: 7, height: 7).help("Editor did not start")
        case .running, .none:
            EmptyView()
        }
    }
}
