import Foundation

/// The AI assistant in VS Code.
public enum EditorAssistant: String, Codable, CaseIterable, Sendable {
    /// Turns off the chat and the AI features that VS Code has built in. The Claude Code extension stays.
    case claude
    /// Keeps the chat of VS Code with Copilot.
    case copilot

    public var title: String {
        switch self {
        case .claude: return "Claude Code"
        case .copilot: return "Copilot"
        }
    }
}

/// Settings that the user changes in the app. Stored as JSON.
/// The coding keys are part of the stored format: do not rename them.
public struct AppSettings: Codable, Equatable, Sendable {
    /// Folder that holds the projects and the `worktrees` folder.
    public var workspaceRootPath: String?
    /// `true` blocks all outgoing traffic except the allowed hosts. `containerSettings(projectPath:)` turns it off
    /// for a project with the network **Full**. Not saved: up to 0.3 the settings had a switch for all projects.
    public var firewallEnabled: Bool
    /// `true` mounts the root file system of the container as read-only.
    public var readOnlyRoot: Bool
    public var cpus: Int
    /// Memory per container and VM in GB, for the projects without a value in `projectMemoryGB`.
    public var memoryGB: Int
    /// The memory of the containers and VMs of a project in GB, by project path. See `memoryGB(projectPath:)`.
    public var projectMemoryGB: [String: Int] = [:]
    /// The projects whose containers do not start when a folder is selected or the app starts, by project path.
    public var projectsWithoutAutoStart: [String] = []
    /// The projects whose VMs start when a folder is selected or the app starts, by project path.
    public var projectsWithVMAutoStart: [String] = []
    /// The ports that the user sets for the container of a folder, by path. See `PortMapping`.
    public var portMappings: [String: [PortMapping]] = [:]
    /// Hosts that containers can reach in addition to the built-in list: the hosts of **Network Access** of the project,
    /// from `containerSettings(projectPath:)`. Not saved: up to 0.3 the settings had hosts for all projects.
    public var extraAllowedHosts: [String]
    /// The app stops an editor that was not selected for this many minutes. 0 means never.
    public var idleStopMinutes: Int
    /// Host that containers push to with the git token from the Keychain, for example `github.com`.
    public var gitHost: String
    /// What the app shows first for a project. `nil` until the user picks it the first time.
    public var defaultView: WorkView?
    /// `true` moves each branch forward to its upstream branch after each fetch, when it has no own commits.
    public var autoUpdateBranches = false
    /// `true` pushes the branch after each commit in **Git**.
    public var pushesAfterCommit = false
    /// The paths of the projects in the order of the sidebar. A project that is not in it comes last. See `ordered(_:)`.
    public var projectOrder: [String] = []
    /// The groups of folders from different projects, in the order of the sidebar.
    public var groups: [FolderGroup] = []
    /// What the main button does when the branch has own commits: rebase or merge.
    public var mainSyncDefault = MainSyncAction.rebase
    /// When the app starts, it starts the editors of this many of the last used targets. 0 turns it off.
    public var warmStartCount = 3
    /// Not read: up to 0.3 the settings had forwarded ports for all containers. `portMappings` of each container replace them.
    public var forwardedPorts: [Int] = []
    public var editorAssistant = EditorAssistant.claude
    /// The accent color of the app.
    public var theme = AppTheme.ocean
    /// Light, dark or retro, for the app, VS Code and the terminal.
    public var appearance = AppAppearance.system
    /// `false` keeps the terminal dark, also in light mode. `true` gives it the colors of `appearance`.
    public var terminalMatchesApp = false
    /// The `TerminalProfile.id` that a new terminal tab runs.
    public var defaultTerminal = TerminalProfile.container.id
    /// The targets whose branch moves forward after each fetch when no file is changed, by path.
    /// Since **Update Automatically** is on by default, `pathsWithoutAutoUpdate` decides. Older versions read this key.
    public var autoUpdatePaths: [String] = []
    /// The targets where the user turned **Update Automatically** off, by path.
    public var pathsWithoutAutoUpdate: [String] = []
    /// The targets that run VS Code and the terminal on the Mac, without a container, by path.
    public var pathsWithoutContainer: [String] = []
    /// The projects whose folders all run without a container, also the worktrees that come later, by project path.
    public var projectsWithoutContainer: [String] = []
    /// The projects whose folders run in a macOS VM of Tart, by project path.
    public var projectsInVM: [String] = []
    /// The projects whose VMs have the full network, without the host-only network and the proxy of the app, by project path.
    public var projectsWithOpenVMNetwork: [String] = []
    /// The `VMImage.reference` of the VMs of a project, by project path. No entry: `VMImage.standard`.
    public var vmImages: [String: String] = [:]
    /// The `LinuxSystem` of the containers of a project, by project path. No entry: `LinuxSystem.standard`.
    public var linuxSystems: [String: String] = [:]
    /// The versions that the user picked for the containers of a project, by project path and `DevTool`. See `toolChoice`.
    public var toolVersions: [String: [String: String]] = [:]
    /// The targets that run in a VM in place of the runtime of their project, by path.
    public var pathsInVM: [String] = []
    /// The targets that run in a container in place of the runtime of their project, by path.
    public var pathsInContainer: [String] = []
    /// The environments that the projects can pick, in the order of the settings.
    public var environments: [ContainerEnvironment] = []
    /// The `ContainerEnvironment.id` of each project, by project path. A project without one uses **Default**.
    public var environmentIDs: [String: UUID] = [:]
    /// `true` shows the tabs of the terminal in a column on the left, not in a bar at the top.
    public var terminalTabsOnLeft = false
    /// The views that the user turned off in the settings, like **GitHub**. See `WorkView.hideable`.
    public var hiddenViews: [WorkView] = []
    /// How **Claude** in the sidebar shows Claude Code.
    public var claudeMode = ClaudeMode.chat
    /// The paths of the last used targets, the newest first.
    public private(set) var recentTargetPaths: [String] = []

    /// `false` when the folder runs on the Mac or in a VM.
    public func usesContainer(_ target: EditorTarget) -> Bool { runtime(target) == .container }

    /// **Update Automatically** of the folder in `path`. It is on by default.
    public func updatesAutomatically(_ path: String) -> Bool { !pathsWithoutAutoUpdate.contains(path) }

    public mutating func setUpdatesAutomatically(_ updates: Bool, path: String) {
        Self.set(updates, path: path, in: &autoUpdatePaths)
        Self.set(!updates, path: path, in: &pathsWithoutAutoUpdate)
    }

    /// Tells if a fetch moves the branch of `path` forward: with the setting for all branches,
    /// or with the switch of the folder when `changedFiles` is 0.
    public func updatesAfterFetch(_ path: String, changedFiles: Int?) -> Bool {
        autoUpdateBranches || (updatesAutomatically(path) && changedFiles == 0)
    }

    static func set(_ isIn: Bool, path: String, in paths: inout [String]) {
        paths.removeAll { $0 == path }
        if isIn { paths.append(path) }
    }

    /// The most paths that `recentTargetPaths` keeps.
    public static let maxRecentTargets = 4

    /// Puts `path` first in `recentTargetPaths`.
    public mutating func markRecent(_ path: String) {
        recentTargetPaths = Array(([path] + recentTargetPaths.filter { $0 != path }).prefix(Self.maxRecentTargets))
    }

    /// The paths of the editors that start with the app.
    public var warmStartPaths: [String] { Array(recentTargetPaths.prefix(max(0, warmStartCount))) }

    public static let defaults = AppSettings(
        workspaceRootPath: nil,
        firewallEnabled: true,
        readOnlyRoot: true,
        cpus: 4,
        memoryGB: 4,
        extraAllowedHosts: [],
        idleStopMinutes: 30,
        gitHost: "github.com",
        defaultView: nil
    )

    public init(workspaceRootPath: String?, firewallEnabled: Bool, readOnlyRoot: Bool,
                cpus: Int, memoryGB: Int, extraAllowedHosts: [String], idleStopMinutes: Int,
                gitHost: String, defaultView: WorkView? = nil) {
        self.workspaceRootPath = workspaceRootPath
        self.firewallEnabled = firewallEnabled
        self.readOnlyRoot = readOnlyRoot
        self.cpus = cpus
        self.memoryGB = memoryGB
        self.extraAllowedHosts = extraAllowedHosts
        self.idleStopMinutes = idleStopMinutes
        self.gitHost = gitHost
        self.defaultView = defaultView
    }

    enum CodingKeys: String, CodingKey {
        case workspaceRootPath
        case readOnlyRoot
        case cpus
        case memoryGB
        case idleStopMinutes
        case gitHost
        case defaultView
        case autoUpdateBranches
        case warmStartCount
        case recentTargetPaths
        case forwardedPorts
        case mainSyncDefault
        case editorAssistant
        case theme
        case defaultTerminal
        case pathsWithoutContainer
        case autoUpdatePaths
        case pathsWithoutAutoUpdate
        case projectsWithoutContainer
        case projectsInVM
        case pathsInVM
        case projectsWithOpenVMNetwork
        case vmImages
        case linuxSystems
        case toolVersions
        case pathsInContainer
        case environments
        case environmentIDs
        case hiddenViews
        case terminalTabsOnLeft
        case appearance
        case terminalMatchesApp
        case projectMemoryGB
        case projectsWithoutAutoStart
        case projectsWithVMAutoStart
        case portMappings
        case pushesAfterCommit
        case groups
        case projectOrder
        case claudeMode
    }

    /// Missing keys get the default value, so settings from older versions still load.
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let fallback = AppSettings.defaults
        workspaceRootPath = try container.decodeIfPresent(String.self, forKey: .workspaceRootPath)
        // The switch and the hosts for all projects of older versions do not apply anymore. Network Access of each project replaces them.
        firewallEnabled = fallback.firewallEnabled
        readOnlyRoot = try container.decodeIfPresent(Bool.self, forKey: .readOnlyRoot) ?? fallback.readOnlyRoot
        cpus = try container.decodeIfPresent(Int.self, forKey: .cpus) ?? fallback.cpus
        memoryGB = try container.decodeIfPresent(Int.self, forKey: .memoryGB) ?? fallback.memoryGB
        extraAllowedHosts = fallback.extraAllowedHosts
        idleStopMinutes = try container.decodeIfPresent(Int.self, forKey: .idleStopMinutes) ?? fallback.idleStopMinutes
        gitHost = try container.decodeIfPresent(String.self, forKey: .gitHost) ?? fallback.gitHost
        // An unknown value from a newer version asks again.
        defaultView = try? container.decodeIfPresent(WorkView.self, forKey: .defaultView)
        autoUpdateBranches = try container.decodeIfPresent(Bool.self, forKey: .autoUpdateBranches)
            ?? fallback.autoUpdateBranches
        warmStartCount = try container.decodeIfPresent(Int.self, forKey: .warmStartCount) ?? fallback.warmStartCount
        recentTargetPaths = try container.decodeIfPresent([String].self, forKey: .recentTargetPaths) ?? []
        forwardedPorts = fallback.forwardedPorts
        // An unknown value from a newer version gets the default.
        mainSyncDefault = (try? container.decodeIfPresent(MainSyncAction.self, forKey: .mainSyncDefault)) ?? fallback.mainSyncDefault
        editorAssistant = (try? container.decodeIfPresent(EditorAssistant.self, forKey: .editorAssistant)) ?? fallback.editorAssistant
        theme = (try? container.decodeIfPresent(AppTheme.self, forKey: .theme)) ?? fallback.theme
        defaultTerminal = try container.decodeIfPresent(String.self, forKey: .defaultTerminal) ?? fallback.defaultTerminal
        pathsWithoutContainer = try container.decodeIfPresent([String].self, forKey: .pathsWithoutContainer) ?? []
        autoUpdatePaths = try container.decodeIfPresent([String].self, forKey: .autoUpdatePaths) ?? []
        pathsWithoutAutoUpdate = try container.decodeIfPresent([String].self, forKey: .pathsWithoutAutoUpdate) ?? []
        projectsWithoutContainer = try container.decodeIfPresent([String].self, forKey: .projectsWithoutContainer) ?? []
        projectsInVM = try container.decodeIfPresent([String].self, forKey: .projectsInVM) ?? []
        pathsInVM = try container.decodeIfPresent([String].self, forKey: .pathsInVM) ?? []
        projectsWithOpenVMNetwork = try container.decodeIfPresent([String].self, forKey: .projectsWithOpenVMNetwork) ?? []
        vmImages = try container.decodeIfPresent([String: String].self, forKey: .vmImages) ?? [:]
        linuxSystems = try container.decodeIfPresent([String: String].self, forKey: .linuxSystems) ?? [:]
        toolVersions = try container.decodeIfPresent([String: [String: String]].self, forKey: .toolVersions) ?? [:]
        pathsInContainer = try container.decodeIfPresent([String].self, forKey: .pathsInContainer) ?? []
        environments = try container.decodeIfPresent([ContainerEnvironment].self, forKey: .environments) ?? []
        environmentIDs = try container.decodeIfPresent([String: UUID].self, forKey: .environmentIDs) ?? [:]
        // An unknown view from a newer version shows all views again.
        hiddenViews = (try? container.decodeIfPresent([WorkView].self, forKey: .hiddenViews)) ?? []
        terminalTabsOnLeft = try container.decodeIfPresent(Bool.self, forKey: .terminalTabsOnLeft) ?? false
        appearance = (try? container.decodeIfPresent(AppAppearance.self, forKey: .appearance)) ?? fallback.appearance
        terminalMatchesApp = try container.decodeIfPresent(Bool.self, forKey: .terminalMatchesApp) ?? false
        projectMemoryGB = try container.decodeIfPresent([String: Int].self, forKey: .projectMemoryGB) ?? [:]
        projectsWithoutAutoStart = try container.decodeIfPresent([String].self, forKey: .projectsWithoutAutoStart) ?? []
        projectsWithVMAutoStart = try container.decodeIfPresent([String].self, forKey: .projectsWithVMAutoStart) ?? []
        portMappings = try container.decodeIfPresent([String: [PortMapping]].self, forKey: .portMappings) ?? [:]
        pushesAfterCommit = try container.decodeIfPresent(Bool.self, forKey: .pushesAfterCommit) ?? false
        groups = try container.decodeIfPresent([FolderGroup].self, forKey: .groups) ?? []
        projectOrder = try container.decodeIfPresent([String].self, forKey: .projectOrder) ?? []
        claudeMode = (try? container.decodeIfPresent(ClaudeMode.self, forKey: .claudeMode)) ?? .chat
    }
}

/// Loads and saves `AppSettings` as a JSON file.
public struct SettingsStore: Sendable {
    public let fileURL: URL

    public init(fileURL: URL) {
        self.fileURL = fileURL
    }

    /// The default location: `~/Library/Application Support/CodeGrail/settings.json`.
    public static func standard() -> SettingsStore {
        SettingsStore(fileURL: AppFolders.applicationSupport.appendingPathComponent("settings.json"))
    }

    /// Returns the defaults when the file is missing or cannot be read.
    public func load() -> AppSettings {
        guard let data = try? Data(contentsOf: fileURL),
              let settings = try? JSONDecoder().decode(AppSettings.self, from: data) else {
            return .defaults
        }
        return settings
    }

    public func save(_ settings: AppSettings) throws {
        try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(settings).write(to: fileURL, options: .atomic)
    }
}
