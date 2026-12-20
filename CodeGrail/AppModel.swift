import AppKit
import Observation
import WorkspaceCore

/// Glue between the views and WorkspaceCore. The logic lives in WorkspaceCore.
@MainActor
@Observable
final class AppModel {
    var settings: AppSettings {
        didSet { try? settingsStore.save(settings) }
    }
    private(set) var snapshot: WorkspaceSnapshot?
    private(set) var sessions: [String: EditorSession] = [:]
    /// Commits ahead of and behind the upstream branch, by target path, from the last fetch.
    var branchSyncs: [String: BranchSync] = [:]
    var selectedPath: String? {
        didSet {
            idle.markUsed(oldValue, at: .now)
            idle.markUsed(selectedPath, at: .now)
            if let target = selectedTarget {
                settings.markRecent(target.path)
                openEditor(for: target)
            }
        }
    }
    var errorMessage: String?
    /// The output of the last clone from GitHub, and the same output in a file for the log terminal.
    private(set) var cloneLog = StartLog()
    private(set) var cloneLogPath: String?
    var hasGitToken = GitTokenStore.load() != nil
    /// The result of the last check of the tools on the Mac.
    var prerequisites: [Prerequisite] = []
    var showsPrerequisites = false
    /// Opens the new worktree sheet for a project.
    var newWorktreeRequest: NewWorktreeRequest?
    /// The question that a terminal asks Claude Code on the Mac.
    var claudeQuestion: ClaudeQuestion?
    /// `true` while the sidebar list has the keyboard focus.
    var sidebarFocused = false
    /// The number of ⌘F presses for each filter field. A field takes the keyboard focus when its number changes.
    var findRequests: [FindTarget: Int] = [:]

    let webViews = WebViewStore()
    let terminals = TerminalStore()
    /// One address for all editors, so that they share the VS Code settings and layout.
    private let proxy = EditorProxy()
    /// All editors use one token: the editor keeps it in a cookie of the shared address.
    private let editorToken = EditorSupport.newToken()

    let runner = ProcessRunner()
    private let settingsStore = SettingsStore.standard()
    let containers: ContainerManager
    /// The recent stats and the data of the day of each container. `watchUsage` fills it.
    var usage = ContainerUsage.load()
    @ObservationIgnored private var idle = IdleTracker()
    @ObservationIgnored var isFetching = false

    init() {
        settings = settingsStore.load()
        containers = ContainerManager(runner: runner)
        Task {
            await refresh()
            warmStart()
        }
        Task { await checkPrerequisites(showsWhenMissing: true) }
        watchUsage()
        Task { [weak self] in
            while true {
                try? await Task.sleep(for: .seconds(60))
                guard let self else { return }
                self.reloadHiddenEditors()
                await self.stopIdleEditors()
            }
        }
        Task { [weak self] in
            while true {
                try? await Task.sleep(for: .seconds(300))
                guard let self else { return }
                await self.fetchAll()
            }
        }
    }

    /// The workspace folder as the last scan found it, else as the settings hold it.
    var workspaceRootPath: String? { snapshot?.rootPath ?? settings.workspaceRootPath }

    var gitHub: GitHubProjects { GitHubProjects(runner: runner) }
    var gitSync: GitSync { GitSync(runner: runner) }

    /// The sidebar selection of the home page. The home page also shows when nothing else is selected.
    nonisolated static let homeSelection = "home"

    var selectedTarget: EditorTarget? {
        selectedPath.flatMap { snapshot?.target(withPath: $0) }
    }

    // MARK: Workspace

    func chooseWorkspaceRoot() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.prompt = "Use as Workspace"
        panel.message = "Select the folder that holds your projects and the worktrees folder."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        settings.workspaceRootPath = url.path
        Task { await refresh() }
    }

    func refresh() async {
        guard let root = settings.workspaceRootPath else { return }
        do {
            let scanned = try await WorkspaceScanner(runner: runner).scan(rootPath: root)
            snapshot = scanned
            // The scanner uses the parent folder when the user selected a project folder.
            if scanned.rootPath != root { settings.workspaceRootPath = scanned.rootPath }
            Task { await fetchAll() }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Clones a GitHub repository into the workspace folder and selects it.
    func cloneProject(_ repository: GitHubRepository) async throws {
        guard let root = workspaceRootPath else { return }
        cloneLog = StartLog()
        let logPath = LogFile.create(name: "clone-" + repository.name)
        cloneLogPath = logPath
        let path = try await gitHub.clone(repository, rootPath: root,
                                          folderExists: { FileManager.default.fileExists(atPath: $0) },
                                          onOutput: { [weak self] text in
            LogFile.append(text, to: logPath)
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.cloneLog.append(text) } }
        })
        await selectClonedProject(at: path)
    }

    func selectClonedProject(at path: String) async {
        await refresh()
        selectedPath = path
    }

    // MARK: Editors

    /// Starts the editors of the last used targets in the background, so that they are ready when selected.
    private func warmStart() {
        for path in settings.warmStartPaths {
            guard let target = snapshot?.target(withPath: path) else { continue }
            // Like a selection: the idle stop stops it when the user does not use it.
            idle.markUsed(path, at: .now)
            openEditor(for: target)
        }
    }

    func openEditor(for target: EditorTarget) {
        if let session = sessions[target.path], !isFailed(session.state) { return }
        let name = ContainerSpec.containerName(for: target)
        sessions[target.path] = EditorSession(containerName: name, state: .starting(.services),
                                                    logPath: LogFile.create(name: name))
        Task { await start(target) }
    }

    func restartEditor(for target: EditorTarget) {
        Task {
            await stopEditor(for: target)
            openEditor(for: target)
        }
    }

    func stopEditor(for target: EditorTarget) async {
        await stopEditor(path: target.path)
    }

    func stopAllEditors() async {
        for path in sessions.keys {
            webViews.remove(path: path)
            terminals.closeContainerTerminals(path: path)
        }
        sessions.removeAll()
        idle = IdleTracker()
        await containers.stopAll()
    }

    /// Reloads the editors that were hidden for 15 minutes, so that they use the newest VS Code server
    /// and the updated extensions. A Claude Code session in the VS Code panel starts again.
    func reloadHiddenEditors() {
        for path in idle.pathsToReload(at: .now, minutes: 15, selectedPath: selectedPath) {
            if case .running = sessions[path]?.state { webViews.reload(path: path) }
        }
    }

    /// Stops the editors that were not selected for the time in the settings.
    func stopIdleEditors() async {
        let paths = idle.idlePaths(at: .now, minutes: settings.idleStopMinutes, selectedPath: selectedPath)
        for path in paths {
            await stopEditor(path: path)
        }
    }

    private func stopEditor(path: String) async {
        idle.forget(path)
        guard let session = sessions[path] else { return }
        sessions[path] = nil
        webViews.remove(path: path)
        terminals.closeContainerTerminals(path: path)
        proxy.setRoute(session.containerName, port: nil)
        await containers.stop(containerName: session.containerName)
    }

    func rebuildImage() {
        Task {
            await stopAllEditors()
            do {
                try await containers.rebuildImage(userID: getuid())
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    private func start(_ target: EditorTarget) async {
        let report = reporter(for: target.path)
        do {
            try await containers.prepare(userID: getuid(), report: report)
            try proxy.start()

            guard let port = EditorSupport.freePort() else {
                throw CocoaError(.featureUnsupported, userInfo: [NSLocalizedDescriptionKey: "No free port found."])
            }
            let identity = await gitIdentity()
            let ports = PortForwarding.plan(
                ports: PortForwarding.ports(in: target.path, settings: settings.forwardedPorts,
                                            read: { try? String(contentsOfFile: $0, encoding: .utf8) }),
                isFree: EditorSupport.isFree, freePort: EditorSupport.freePort)
            sessions[target.path]?.ports = ports
            let spec = ContainerSpec(target: target, settings: settings, hostPort: port, token: editorToken,
                                     gitIdentity: identity, gitToken: await gitToken(),
                                     hostClaude: try EditorSupport.hostClaude(), proxyPort: Int(EditorProxy.standardPort), ports: ports)
            proxy.setRoute(spec.containerName, port: port)
            try await containers.start(spec, report: report)

            switch await containers.waitForEditor(spec, isReachable: { await EditorSupport.isReachable($0) },
                                                      report: report) {
            case .reachable:
                setState(.running(spec.editorURL), for: target)
            case .stopped:
                setState(.failed("The container stopped. The log shows its last output."), for: target)
            case .timedOut:
                setState(.failed("The editor did not answer in 5 minutes. The log shows the container output."), for: target)
            }
        } catch ContainerManagerError.notInstalled {
            setState(.missingContainerTool, for: target)
        } catch {
            setState(.failed(error.localizedDescription), for: target)
        }
    }

    /// Gives the start events to the session of `path` on the main thread, in their order.
    private func reporter(for path: String) -> StartReport {
        { [weak self] event in
            DispatchQueue.main.async {
                MainActor.assumeIsolated { self?.handle(event, path: path) }
            }
        }
    }

    private func handle(_ event: StartEvent, path: String) {
        // The session is gone when the user stopped the editor while it started.
        guard sessions[path] != nil else { return }
        switch event {
        case .step(let step):
            // A step can arrive after the start ended. It must not hide the result.
            if case .starting = sessions[path]?.state { sessions[path]?.state = .starting(step) }
        case .output(let text):
            sessions[path]?.log.append(text)
            if let file = sessions[path]?.logPath { LogFile.append(text, to: file) }
        case .containerOutput(let text):
            if let added = sessions[path]?.log.setContainerOutput(text), let file = sessions[path]?.logPath {
                LogFile.append(added, to: file)
            }
        }
    }

    private func setState(_ state: EditorState, for target: EditorTarget) {
        // The session is gone when the user stopped the editor while it started.
        guard sessions[target.path] != nil else { return }
        sessions[target.path]?.state = state
    }

    private func isFailed(_ state: EditorState) -> Bool {
        switch state {
        case .failed, .missingContainerTool: return true
        case .starting, .running: return false
        }
    }
}
