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
    var sessions: [String: EditorSession] = [:]
    /// Commits ahead of and behind the upstream branch, by target path, from the last fetch.
    var branchSyncs: [String: BranchSync] = [:]
    /// The open pull requests of each project on GitHub, by project path, from the last fetch.
    var openPullRequests: [String: [PullRequest]] = [:]
    /// The number of changed files that are not committed, by target path. `watchChangedFiles` fills it.
    var changedFileCounts: [String: Int] = [:]
    var selectedPath: String? {
        didSet {
            if selectedPath != oldValue { (heldOverviewPath, readyNotice) = (nil, nil) }
            closeSubViews()
            idle.markUsed(oldValue, at: .now)
            idle.markUsed(selectedPath, at: .now)
            if let target = selectedTarget {
                settings.markRecent(target.path)
                if settings.startsAutomatically(target) { openEditor(for: target) }
            }
        }
    }
    /// The selected folder that stays on **Overview** although its editor got ready. See `noteReady`.
    var heldOverviewPath: String?
    var readyNotice: ReadyNotice?
    var errorMessage: String?
    /// The project whose **Network Access** shows as a sub view, or `nil`.
    var networkAccessPath: String?
    /// The folder whose **Folder Sizes** shows as a sub view, or `nil`.
    var folderSizesPath: String?
    /// `true` while **Open Quickly** (⌘G) shows.
    var showsQuickOpen = false
    /// The action of **Open Quickly** that runs when its sheet closes, so that the action can open a sub view.
    @ObservationIgnored var pendingQuickAction: QuickAction?
    /// `true` while **Clone from GitHub** shows as a sub view.
    var showsCloneProject = false
    /// The group of **New Group** or **Edit Group** while it shows as a sub view. A new group is not in the settings.
    var editedGroup: FolderGroup?
    /// The chat of **Claude** at the bottom of the sidebar.
    var claudeChats = ClaudeChats()
    /// The clones that run or failed. See `AppModel+Clone.swift`.
    var clones: [ProjectClone] = []
    /// The repository that **Clone from GitHub** shows alone, from a link or from **Home**. `nil` shows the list.
    var pendingClone: GitHubRepository?
    /// The result of the last check of the tools on the Mac.
    var prerequisites: [Prerequisite] = []
    /// `true` while **Before You Start** shows as a sub view.
    var showsPrerequisites = false
    /// Shows **New Branch** or a check out of a project as a sub view.
    var newWorktreeRequest: NewWorktreeRequest?
    /// `true` while the sidebar list has the keyboard focus.
    var sidebarFocused = false
    /// The number of ⌘F presses for each filter field. A field takes the keyboard focus when its number changes.
    var findRequests: [FindTarget: Int] = [:]

    let webViews = WebViewStore()
    let localEditor = LocalEditorServer()
    let terminals = TerminalStore()
    /// One address for all editors, so that they share the VS Code settings and layout.
    let proxy = EditorProxy()
    /// All editors use one token: the editor keeps it in a cookie of the shared address.
    let editorToken = EditorSupport.newToken()

    let runner = ProcessRunner()
    private let settingsStore = SettingsStore.standard()
    let containers: ContainerManager
    var vms: TartVM { TartVM(runner: runner) }
    /// The firewall proxy of each VM with the host-only network, by VM name.
    @ObservationIgnored var vmProxies: [String: HostFilterProxy] = [:]
    /// The listeners on the Mac for the servers in the containers.
    let portForwarders = PortForwarders()
    /// The pages that programs in a container asked to open before their server was forwarded, by path, with the tries left.
    @ObservationIgnored var waitingPages: [String: [String: Int]] = [:]
    /// The link that the user clicked to a port of the container that is not forwarded.
    var portNotice: PortNotice?
    /// The recent stats and the data of the day of each container. `watchUsage` fills it.
    var usage = ContainerUsage.load()
    /// The folders whose Claude Code in VS Code waits for the user, by path. See `checkEditorAttention`.
    var editorAttention: Set<String> = []
    /// How often each folder ran each command, for the command buttons.
    var commands = FolderCommands.load()
    /// The commands of the project files of each folder, by path. `loadProjectActions` fills it.
    var projectActions: [String: [ProjectActionGroup]] = [:]
    /// The last lists of **Home**, which show until the new ones are ready.
    var home = HomeContent.load() {
        didSet { try? home.save() }
    }
    /// The last lists of each **Overview**, which show until the new ones are ready.
    var overviews = OverviewCache.load() {
        didSet { try? overviews.save() }
    }
    @ObservationIgnored private var idle = IdleTracker()
    /// The start of each editor, by path. A stop cancels it.
    @ObservationIgnored var starts: [String: Task<Void, Never>] = [:]
    /// The last stop or delete of each editor, by path. The next start waits for it, because it uses the same container name.
    @ObservationIgnored var stops: [String: Task<Void, Never>] = [:]
    @ObservationIgnored var isFetching = false
    /// Counts the fetches of all projects that ended, so that **Home** reads its lists again.
    var fetchCount = 0

    init() {
        OldGitToken.delete()
        settings = settingsStore.load()
        containers = ContainerManager(runner: runner)
        terminals.runtime = { [weak self] in self?.runtime($0) ?? .container }
        terminals.commandRan = { [weak self] in self?.recordCommand($0, path: $1) }
        terminals.linkClicked = { [weak self] in self?.openTerminalLink($0, path: $1, inContainer: $2) }
        webViews.openLink = { [weak self] in self?.openEditorLink($0, editor: $1, path: $2) }
        terminals.hiddenViews = { [weak self] in self?.settings.hiddenViews ?? [] }
        Task {
            await localEditor.stop()
            await refresh()
            warmStart()
        }
        Task { await checkPrerequisites(showsWhenMissing: true) }
        watchUsage()
        watchPorts()
        watchChangedFiles()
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

    func refresh() async {
        guard let root = settings.workspaceRootPath else { return }
        do {
            let scanned = try await WorkspaceScanner(runner: runner).scan(rootPath: root)
            snapshot = scanned
            updateSnapshot()
            overviews.keep(scanned.projects)
            // The scanner uses the parent folder when the user selected a project folder.
            if scanned.rootPath != root { settings.workspaceRootPath = scanned.rootPath }
            Task { await fetchAll() }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Reads the project order and the groups of the settings again, with the folders of the last scan.
    func updateSnapshot() {
        // Read the projects first: the closure must not read `snapshot` while the assignment changes it.
        let projects = ProjectClone.complete(settings.ordered(snapshot?.projects ?? []), clones: clones)
        snapshot?.projects = projects
        snapshot?.groups = settings.groups.map { $0.target(projects: projects) }
    }

    // MARK: Editors

    /// Starts the editors of the last used targets in the background, so that they are ready when selected.
    private func warmStart() {
        for path in settings.warmStartPaths {
            guard let target = snapshot?.target(withPath: path), settings.startsAutomatically(target) else { continue }
            // Like a selection: the idle stop stops it when the user does not use it.
            idle.markUsed(path, at: .now)
            openEditor(for: target)
        }
    }

    func openEditor(for target: EditorTarget) {
        if let session = sessions[target.path], !isFailed(session.state) { return }
        let runtime = settings.runtime(target)
        let name = switch runtime {
        case .mac: LocalEditor.routeName
        case .container: ContainerSpec.containerName(for: target)
        case .vm: TartVM.name(for: target)
        }
        sessions[target.path] = EditorSession(containerName: name, state: .starting(.services),
                                                    logPath: LogFile.create(name: name))
        starts[target.path] = Task {
            await stops[target.path]?.value
            guard !Task.isCancelled else { return }
            // The links of a group point to its folders of now.
            if target.kind == .group {
                do { try FolderGroup.writeLinks(of: target) } catch { return setState(.failed(error.localizedDescription), for: target) }
            }
            switch runtime {
            case .mac: await startLocal(target)
            case .container: await start(target)
            case .vm: await startVM(target)
            }
        }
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
        starts.values.forEach { $0.cancel() }
        starts.removeAll()
        idle = IdleTracker()
        await localEditor.stop()
        await containers.stopAll()
        await vms.stopAll()
        vmProxies.values.forEach { $0.stop() }
        vmProxies.removeAll()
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
        guard let session = sessions[path] else {
            await stops[path]?.value
            return
        }
        sessions[path] = nil
        starts.removeValue(forKey: path)?.cancel()
        portForwarders.set([], address: "", owner: path)
        webViews.remove(path: path)
        terminals.closeContainerTerminals(path: path)
        let name = session.containerName
        let stop = Task {
            if name == LocalEditor.routeName { return await stopLocalEditorIfUnused() }
            proxy.setRoute(name, port: nil)
            vmProxies.removeValue(forKey: name)?.stop()
            if TartVM.isVM(name) { await vms.stop(name: name) } else { await containers.stop(containerName: name) }
        }
        stops[path] = stop
        await stop.value
    }

    func rebuildImage() {
        Task {
            await stopAllEditors()
            do {
                try await containers.rebuild(usedImages, userID: getuid())
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}
