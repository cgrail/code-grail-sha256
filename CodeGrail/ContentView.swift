import AppKit
import SwiftUI
import WorkspaceCore

struct ContentView: View {
    @Environment(AppModel.self) private var model

    private var windowTitle: (title: String, subtitle: String) {
        if model.showsWorkspaceTerminal { return ("Terminal", model.workspaceTerminalTarget.path) }
        if model.showsSettings { return ("Settings", "") }
        return model.snapshot?.windowTitle(forSelection: model.selectedPath) ?? ("Code Grail", "")
    }

    var body: some View {
        @Bindable var model = model
        NavigationSplitView {
            SidebarView(showsCloneProject: $model.showsCloneProject)
                .navigationSplitViewColumnWidth(min: 220, ideal: 260, max: 400)
        } detail: {
            EditorArea(showsCloneProject: $model.showsCloneProject)
        }
        .toolbar {
            ToolbarItem(placement: .navigation) {
                if model.shownNetworkAccessPath != nil {
                    Button { model.networkAccessPath = nil } label: {
                        Label("Back", systemImage: "chevron.backward")
                    }
                    .keyboardShortcut("[", modifiers: .command)
                    .help("Go back to the page before Network Access")
                } else if let path = model.selectedTarget?.path,
                   model.terminals.shownView(for: path, default: model.settings.defaultView) == .network {
                    Button { model.terminals.leaveNetwork(path: path) } label: {
                        Label("Back", systemImage: "chevron.backward")
                    }
                    .keyboardShortcut("[", modifiers: .command)
                    .help("Go back to the view before the network log")
                }
            }
            ToolbarItem(placement: .principal) {
                if let path = model.selectedTarget?.path {
                    WorkViewPicker(path: path)
                } else if let selection = model.selectedPath, let project = model.selectedProject {
                    Picker("View", selection: Binding(get: { model.shownView ?? .overview },
                                                      set: { model.terminals.pickedViews[selection] = $0 })) {
                        ForEach(WorkView.tabs(isProject: true), id: \.self) {
                            Text($0.tabTitle(changedFiles: model.changedFileCounts[project.path] ?? 0, isProject: true)).tag($0)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .help("Show the page of the project, or the git history of its main folder.")
                }
            }
            ToolbarItemGroup {
                if let ports = model.selectedTarget.flatMap({ model.sessions[$0.path]?.ports }), !ports.isEmpty {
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
        .sheet(item: $model.newWorktreeRequest) { request in
            NewWorktreeSheet(projectPath: request.projectPath, mode: request.mode)
        }
        .sheet(isPresented: $model.showsCloneProject) {
            CloneProjectSheet()
        }
        .sheet(isPresented: $model.showsQuickOpen, onDismiss: { model.runPendingQuickAction() }) { QuickOpenView() }
        .sheet(isPresented: $model.showsPrerequisites) {
            PrerequisitesSheet()
        }
        .alert("Open Projects in VS Code or in the Terminal?",
               isPresented: .constant(model.settings.defaultView == nil && model.selectedTarget != nil)) {
            ForEach(WorkView.openable, id: \.self) { view in
                Button(view.title) { model.settings.defaultView = view }
            }
        } message: {
            Text("Both run in the container of the project. You can switch at the top of the window and change the default in the settings.")
        }
        .alert("Error", isPresented: Binding(get: { model.errorMessage != nil },
                                             set: { if !$0 { model.errorMessage = nil } })) {
            Button("OK", role: .cancel) {}
            Button("Ask Claude") { [message = model.errorMessage] in model.askClaude(problem: message) }
        } message: {
            Text(model.errorMessage ?? "")
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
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
                let isSelected = editor.path == model.selectedPath
                let shown = model.terminals.shownView(for: editor.path, default: model.settings.defaultView)
                KeptAliveView(view: model.webViews.webView(path: editor.path, url: editor.url))
                    .opacity(isSelected && shown == .editor ? 1 : 0)
                    .allowsHitTesting(isSelected && shown == .editor)
                if isSelected && shown == .network {
                    NetworkView(path: editor.path)
                }
            }
            // Shells on the Mac stay open when the container stops.
            let workspace = model.workspaceTerminalTarget.path
            let paths = Set(runningEditors.map(\.path)).union(model.terminals.tabs.keys).union(model.showsWorkspaceTerminal ? [workspace] : [])
            ForEach(paths.sorted(), id: \.self) { path in
                let shown = model.terminals.shownView(for: path, default: model.settings.defaultView)
                TerminalLayer(path: path, isShown: model.showsWorkspaceTerminal ? path == workspace
                                                                                : path == model.selectedPath && shown == .terminal)
            }
            overlay
        }
    }

    private var runningEditors: [(path: String, url: URL)] {
        model.sessions.compactMap { path, session in
            if case .running(let url) = session.state { return (path, url) }
            return nil
        }
        .sorted { $0.path < $1.path }
    }

    @ViewBuilder
    private var overlay: some View {
        if model.showsWorkspaceTerminal {
            EmptyView()
        } else if model.showsSettings {
            SettingsView()
        } else if let path = model.shownNetworkAccessPath {
            NetworkAccessView(projectPath: path,
                              access: model.settings.networkAccess(projectPath: path, name: (path as NSString).lastPathComponent))
                .id(path)
        } else if model.settings.workspaceRootPath == nil {
            ContentUnavailableView {
                Label("No Workspace", systemImage: "folder")
            } description: {
                Text("Select the folder that holds your projects and the worktrees folder.")
            } actions: {
                Button("Select Workspace Folder…") { model.chooseWorkspaceRoot() }
            }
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
                  model.terminals.shownView(for: target.path, default: model.settings.defaultView) == .overview {
            OverviewView(target: target).id(target.path)
        } else if let target = model.selectedTarget,
                  model.terminals.shownView(for: target.path, default: model.settings.defaultView) == .history {
            GitHistoryView(path: target.path).id(target.path)
        } else if let target = model.selectedTarget,
                  model.terminals.shownView(for: target.path, default: model.settings.defaultView) == .github {
            GitHubView(target: target).id(target.path)
        } else if let target = model.selectedTarget {
            let session = model.sessions[target.path]
            switch session?.state {
            case .starting(let step):
                if let session { StartingView(step: step, session: session) }
            case .failed(let message):
                if let session {
                    StartFailedView(message: message, session: session) { model.restartEditor(for: target) }
                }
            case .missingContainerTool:
                ContentUnavailableView {
                    Label("Install the Container Tool", systemImage: "shippingbox")
                } description: {
                    Text("The editors run in Linux containers with Apple's container tool. Install its signed package, then try again.")
                } actions: {
                    Link("Download the Container Tool", destination: ContainerManager.downloadURL)
                    Button("Try Again") { model.restartEditor(for: target) }
                }
                .background(.background)
            case .missingTart:
                ContentUnavailableView {
                    Label("Install Tart", systemImage: "macwindow")
                } description: {
                    Text("This folder runs in a macOS VM, and the VMs run with Tart. Install Tart with Homebrew, then try again. Or select Container or Mac in the Sandbox card of the Overview.")
                } actions: {
                    Button("Install with Homebrew") { model.runInWorkspaceTerminal(TartVM.installCommand, name: "Install Tart") }
                        .buttonStyle(.borderedProminent)
                        .help("Run brew install openai/tools/tart in the terminal of the workspace")
                    Link("Tart Website", destination: TartVM.website)
                    Button("Try Again") { model.restartEditor(for: target) }
                    Button("Ask Claude…") { model.askClaude(problem: "Tart is not installed, so a macOS VM cannot start.") }
                }
                .background(.background)
            case .running, .none:
                EmptyView()
            }
        } else {
            HomeView()
        }
    }
}
