import AppKit
import SwiftUI
import WorkspaceCore

struct ContentView: View {
    @Environment(AppModel.self) private var model

    private var windowTitle: (title: String, subtitle: String) {
        if model.showsWorkspaceTerminal { return ("Terminal", model.workspaceTerminalTarget.path) }
        if model.showsClaude { return ("Claude", model.workspaceTerminalTarget.path) }
        if model.showsSettings { return ("Settings", "") }
        if let clone = model.selectedClone { return (clone.repository.name, "Clone") }
        return model.snapshot?.windowTitle(forSelection: model.selectedPath) ?? ("Code Grail", "")
    }

    var body: some View {
        @Bindable var model = model
        NavigationSplitView {
            SidebarView(showsCloneProject: $model.showsCloneProject)
                .navigationSplitViewColumnWidth(min: 220, ideal: 260, max: 400)
        } detail: {
            EditorArea(showsCloneProject: $model.showsCloneProject)
                .safeAreaInset(edge: .top, spacing: 0) { NoticeBars() }
                .overlay(alignment: .bottom) { ReadyToast() }
                // On the content column, so the field is at the right of the toolbar, not in the sidebar section.
                .modifier(ToolbarSearch())
        }
        .toolbar {
            ToolbarItem(placement: .navigation) {
                if model.showsSubView {
                    Button { model.closeSubView() } label: {
                        Label("Back", systemImage: "chevron.backward")
                    }
                    .keyboardShortcut("[", modifiers: .command)
                    .help("Go back to the page before")
                } else if let path = model.selectedTarget?.path,
                   model.terminals.shownView(for: path, default: model.defaultView(for: path)) == .network {
                    Button { model.terminals.leaveNetwork(path: path) } label: {
                        Label("Back", systemImage: "chevron.backward")
                    }
                    .keyboardShortcut("[", modifiers: .command)
                    .help("Go back to the view before the network log")
                }
            }
            ToolbarItem(placement: .principal) {
                if model.showsClaude {
                    Picker("Claude", selection: Binding(get: { model.settings.claudeMode }, set: { model.setClaudeMode($0) })) {
                        ForEach(ClaudeMode.allCases, id: \.self) { Text($0.title) }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .help("Show Claude Code as a chat, or in a terminal on the Mac")
                } else if let path = model.selectedTarget?.path {
                    WorkViewPicker(path: path)
                } else if let selection = model.selectedPath, let project = model.selectedProject {
                    WorkViewTabs(selection: Binding(get: { model.shownView ?? .overview },
                                                    set: { model.terminals.pickedViews[selection] = $0 }), path: project.path)
                    .help("Show the page of the project, or the git history of its main folder.")
                }
            }
            ToolbarItemGroup {
                if let ports = model.selectedTarget.flatMap({ model.sessions[$0.path]?.openPorts }), !ports.isEmpty {
                    Menu {
                        ForEach(ports) { port in
                            Button("Open localhost:\(port.hostPort)" + (port.hostPort == port.containerPort ? "" : " (port \(port.containerPort) in the container)")) {
                                if let url = URL(string: "http://localhost:\(port.hostPort)") { NSWorkspace.shared.open(url) }
                            }
                        }
                    } label: {
                        Label("Ports", systemImage: "point.3.connected.trianglepath.dotted")
                    }
                    .help("Servers in the container that your Mac can reach")
                }
            }
        }
        // Open Quickly is a command palette: it picks an action and closes.
        .sheet(isPresented: $model.showsQuickOpen, onDismiss: { model.runPendingQuickAction() }) { QuickOpenView() }
        .onChange(of: model.selectedPath) { model.seeEditor() }
        .onChange(of: model.shownView) { model.seeEditor() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            model.seeEditor()
            Task { await model.refresh() }
        }
        .navigationTitle(windowTitle.title)
        .navigationSubtitle(windowTitle.subtitle)
        .frame(minWidth: 900, minHeight: 560)
    }
}

/// Shows the editor of the selected target. All running editors stay in the view tree,
/// so a switch does not reload them.
struct EditorArea: View {
    @Environment(AppModel.self) private var model
    @Binding var showsCloneProject: Bool

    var body: some View {
        ZStack {
            ForEach(runningEditors, id: \.path) { editor in
                let isSelected = editor.path == model.selectedPath && !model.showsSubView
                let shown = model.terminals.shownView(for: editor.path, default: model.defaultView(for: editor.path))
                KeptAliveView(view: model.webViews.webView(path: editor.path, url: editor.url))
                    .opacity(isSelected && shown == .editor ? 1 : 0)
                    .allowsHitTesting(isSelected && shown == .editor)
                if isSelected && shown == .network {
                    NetworkView(path: editor.path)
                }
            }
            // Shells on the Mac stay open when the container stops.
            let workspace = model.workspaceTerminalTarget.path
            let paths = Set(runningEditors.map(\.path)).union(model.terminals.tabs.keys).union(macTerminalShown ? [workspace] : [])
            ForEach(paths.sorted(), id: \.self) { path in
                // Without a shell and without a container, the overlay shows **Start** or the progress in its place.
                let hasContent = hasShells(path: path) || runningEditors.contains { $0.path == path }
                TerminalLayer(path: path, isShown: !model.showsSubView && (macTerminalShown ? path == workspace
                                                                                : path == model.selectedPath && showsTerminal(path: path) && hasContent))
            }
            overlay
        }
    }

    /// **Terminal**, or **Claude** in the terminal: both show the tabs of the workspace terminal.
    private var macTerminalShown: Bool { model.showsWorkspaceTerminal || model.showsClaudeTerminal }

    private func showsTerminal(path: String) -> Bool {
        model.terminals.shownView(for: path, default: model.defaultView(for: path)) == .terminal
    }

    private func hasShells(path: String) -> Bool { model.terminals.tabs[path]?.tabs.isEmpty == false }

    private var runningEditors: [(path: String, url: URL)] {
        model.sessions.compactMap { path, session in
            if case .running(let url) = session.state { return (path, url) }
            return nil
        }
        .sorted { $0.path < $1.path }
    }

    @ViewBuilder
    private var overlay: some View {
        if model.showsPrerequisites {
            PrerequisitesView()
        } else if let request = model.newWorktreeRequest {
            NewWorktreeView(projectPath: request.projectPath, mode: request.mode).id(request.id)
        } else if model.showsCloneProject {
            CloneProjectView()
        } else if let group = model.editedGroup {
            NewGroupView(group: group).id(group.id)
        } else if macTerminalShown {
            EmptyView()
        } else if model.showsClaude {
            ClaudeChatView()
        } else if model.showsSettings {
            SettingsView()
        } else if let path = model.shownNetworkAccessPath {
            NetworkAccessView(projectPath: path,
                              folderPath: model.selectedTarget.flatMap { model.settings.usesContainer($0) ? $0.path : nil },
                              access: model.settings.networkAccess(projectPath: path, name: (path as NSString).lastPathComponent))
                .id(path)
        } else if let path = model.shownFolderSizesPath {
            FolderSizesView(path: path).id(path)
        } else if model.settings.workspaceRootPath == nil {
            ContentUnavailableView {
                Label("No Workspace", systemImage: "folder")
            } description: {
                Text("Select the folder that holds your projects and the worktrees folder.")
            } actions: {
                Button("Select Workspace Folder…") { model.chooseWorkspaceRoot() }
            }
        } else if let clone = model.selectedClone {
            ClonePage(clone: clone).id(clone.logPath)
        } else if model.snapshot?.projects.isEmpty == true {
            ContentUnavailableView {
                Label("No Projects", systemImage: "folder.badge.questionmark")
            } description: {
                Text("A project is a folder with a .git folder. Clone a project from GitHub, or select the folder that holds your projects.")
            } actions: {
                Button("Clone from GitHub…") { showsCloneProject = true }
                Button("Select Workspace Folder…") { model.chooseWorkspaceRoot() }
            }
        } else if let project = model.selectedProject {
            if model.shownView == .history {
                GitHistoryView(path: project.path).id(project.path)
            } else {
                ProjectPage(project: project).id(project.path)
            }
        } else if let target = model.selectedTarget,
                  model.terminals.shownView(for: target.path, default: model.defaultView(for: target.path)) == .overview {
            if target.kind == .group {
                GroupOverview(target: target).id(target.path)
            } else {
                OverviewView(target: target).id(target.path)
            }
        } else if let target = model.selectedTarget,
                  model.terminals.shownView(for: target.path, default: model.defaultView(for: target.path)) == .history {
            GitHistoryView(path: target.path).id(target.path)
        } else if let target = model.selectedTarget,
                  model.terminals.shownView(for: target.path, default: model.defaultView(for: target.path)) == .github {
            GitHubView(target: target).id(target.path)
        } else if let target = model.selectedTarget,
                  model.terminals.shownView(for: target.path, default: model.defaultView(for: target.path)) == .vm {
            VMScreenView(target: target).id(target.path)
        } else if let target = model.selectedTarget {
            let session = model.sessions[target.path]
            switch session?.state {
            case .starting(let step):
                if let session { StartingView(step: step, session: session, image: model.settings.vmImage(projectPath: target.projectPath)) }
            case .failed(let message):
                if let session {
                    StartFailedView(message: message, session: session) { model.restartEditor(for: target) }
                }
            case .missingContainerTool:
                ContentUnavailableView {
                    Label("Install the Container Tool", systemImage: "shippingbox")
                } description: {
                    Text(ContainerToolMissingNotice.text)
                } actions: {
                    ContainerToolMissingNotice.Actions()
                }
                .background(.background)
            case .missingTart:
                ContentUnavailableView {
                    Label("Install Tart", systemImage: "macwindow")
                } description: {
                    Text(TartMissingNotice.text)
                } actions: {
                    TartMissingNotice.Actions()
                }
                .background(.background)
            case .macFirewallBlocks:
                ContentUnavailableView {
                    Label("Allow Code Grail in the Firewall", systemImage: "network.badge.shield.half.filled")
                } description: {
                    Text(MacFirewallNotice.text)
                } actions: {
                    MacFirewallNotice.Actions(projectPath: target.projectPath)
                }
                .background(.background)
            case .none where showsTerminal(path: target.path) && hasShells(path: target.path):
                // The shells on the Mac work without the container.
                EmptyView()
            case .none:
                let runtime = model.settings.runtime(target)
                ContentUnavailableView {
                    Label(runtime == .mac ? "VS Code Does Not Run" : "The \(runtime.title) Does Not Run",
                          systemImage: runtime == .vm ? "macwindow" : "shippingbox")
                } description: {
                    Text("Start it to use VS Code and the terminal. The **Sandbox** card of the project sets if it starts when you select a folder.")
                } actions: {
                    Button("Start", systemImage: "play.fill") { model.openEditor(for: target) }
                }
                .background(.background)
            case .running:
                EmptyView()
            }
        } else {
            HomeView()
        }
    }
}
