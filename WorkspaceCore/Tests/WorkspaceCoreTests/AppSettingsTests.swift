import XCTest
@testable import WorkspaceCore

final class AppSettingsTests: XCTestCase {
    private func temporaryStore() -> SettingsStore {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathComponent("settings.json")
        return SettingsStore(fileURL: url)
    }

    func testTheOldFirewallSwitchAndHostsForAllProjectsDoNotApply() throws {
        let old = Data(#"{"firewallEnabled":false,"extraAllowedHosts":["pypi.org"],"cpus":2}"#.utf8)
        let settings = try JSONDecoder().decode(AppSettings.self, from: old)
        XCTAssertTrue(settings.firewallEnabled)
        XCTAssertEqual(settings.extraAllowedHosts, [])
        XCTAssertEqual(settings.cpus, 2)
    }

    func testMissingFileGivesDefaults() {
        XCTAssertEqual(temporaryStore().load(), .defaults)
    }

    func testSaveAndLoad() throws {
        let store = temporaryStore()
        var settings = AppSettings.defaults
        settings.workspaceRootPath = "/Users/me/ws"
        settings.cpus = 2
        settings.defaultView = .terminal
        settings.terminalTabsOnLeft = true
        settings.appearance = .retro
        settings.terminalMatchesApp = true
        settings.markRecent("/Users/me/ws/project1")
        settings.environments = [ContainerEnvironment(name: "Python", hosts: ["pypi.org"])]
        settings.setEnvironment(settings.environments[0].id, projectPath: "/Users/me/ws/project1")
        try store.save(settings)
        XCTAssertEqual(store.load(), settings)
    }

    func testOldFileWithMissingKeysLoads() throws {
        let store = temporaryStore()
        try FileManager.default.createDirectory(at: store.fileURL.deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        try Data(#"{"workspaceRootPath":"/ws","cpus":8}"#.utf8).write(to: store.fileURL)

        let settings = store.load()
        XCTAssertEqual(settings.workspaceRootPath, "/ws")
        XCTAssertEqual(settings.cpus, 8)
        XCTAssertEqual(settings.memoryGB, AppSettings.defaults.memoryGB)
        XCTAssertTrue(settings.firewallEnabled)
        XCTAssertEqual(settings.idleStopMinutes, 30)
        XCTAssertNil(settings.defaultView)
        XCTAssertFalse(settings.terminalTabsOnLeft)
        XCTAssertEqual(settings.appearance, .system)
        XCTAssertFalse(settings.terminalMatchesApp)
    }

    func testUnknownDefaultViewAsksAgain() throws {
        let data = Data(#"{"cpus":2,"defaultView":"browser"}"#.utf8)
        let settings = try JSONDecoder().decode(AppSettings.self, from: data)
        XCTAssertNil(settings.defaultView)
        XCTAssertEqual(settings.cpus, 2)
    }

    func testThemeLoadsAndAnUnknownThemeGetsTheDefault() throws {
        let grape = try JSONDecoder().decode(AppSettings.self, from: Data(#"{"theme":"grape"}"#.utf8))
        XCTAssertEqual(grape.theme, .grape)
        let unknown = try JSONDecoder().decode(AppSettings.self, from: Data(#"{"theme":"neon"}"#.utf8))
        XCTAssertEqual(unknown.theme, .ocean)
        XCTAssertEqual(AppTheme.allCases.map(\.title), ["Ocean", "Grape", "Forest", "Graphite"])
        XCTAssertEqual(AppAppearance.allCases.map(\.title), ["System", "Light", "Dark", "Retro"])
        let unknownLook = try JSONDecoder().decode(AppSettings.self, from: Data(#"{"appearance":"neon"}"#.utf8))
        XCTAssertEqual(unknownLook.appearance, .system)
        XCTAssertEqual(WorkView.allCases.map(\.title), ["Overview", "VS Code", "Terminal", "Network", "Git", "GitHub", "VM"])
        XCTAssertEqual(EditorAssistant.allCases.map(\.title), ["Claude Code", "Copilot"])
    }

    func testDefaultTerminalLoadsAndIsTheContainerInOldFiles() throws {
        let fish = try JSONDecoder().decode(AppSettings.self, from: Data(#"{"defaultTerminal":"/opt/homebrew/bin/fish"}"#.utf8))
        XCTAssertEqual(fish.defaultTerminal, "/opt/homebrew/bin/fish")
        let old = try JSONDecoder().decode(AppSettings.self, from: Data("{}".utf8))
        XCTAssertEqual(old.defaultTerminal, "container")
    }

    func testBrokenFileGivesDefaults() throws {
        let store = temporaryStore()
        try FileManager.default.createDirectory(at: store.fileURL.deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        try Data("not json".utf8).write(to: store.fileURL)
        XCTAssertEqual(store.load(), .defaults)
    }

    func testRecentTargetsKeepTheNewestFirstWithoutDuplicates() {
        var settings = AppSettings.defaults
        for path in ["/a", "/b", "/c", "/a", "/d", "/e"] { settings.markRecent(path) }
        XCTAssertEqual(settings.recentTargetPaths, ["/e", "/d", "/a", "/c"])
        XCTAssertEqual(settings.warmStartPaths, ["/e", "/d", "/a"])
        settings.warmStartCount = 0
        XCTAssertEqual(settings.warmStartPaths, [])
    }

    func testStoredKeysKeepTheirNames() throws {
        var all = AppSettings.defaults
        all.defaultView = .editor
        let data = try JSONEncoder().encode(all)
        let keys = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any]).keys
        XCTAssertEqual(Set(keys), ["readOnlyRoot", "cpus", "memoryGB",
                                   "idleStopMinutes", "defaultView", "autoUpdateBranches",
                                   "warmStartCount", "recentTargetPaths", "forwardedPorts", "mainSyncDefault",
                                   "editorAssistant", "theme", "defaultTerminal", "pathsWithoutContainer", "autoUpdatePaths", "pathsWithoutAutoUpdate", "projectsWithoutContainer",
                                   "projectsInVM", "pathsInVM", "pathsInContainer", "projectsWithOpenVMNetwork", "vmImages", "linuxSystems", "toolVersions", "environments", "environmentIDs",
                                   "hiddenViews", "viewOrder", "terminalTabsOnLeft", "appearance", "terminalMatchesApp", "projectMemoryGB",
                                   "projectsWithoutAutoStart", "projectsWithVMAutoStart", "portMappings", "pushesAfterCommit", "groups", "claudeMode", "projectOrder"])
    }

    func testAFolderCanRunWithoutAContainer() throws {
        let target = Sample.worktree("a", project: "app")
        var settings = try JSONDecoder().decode(AppSettings.self, from: Data("{}".utf8))
        XCTAssertTrue(settings.usesContainer(target))
        settings.setRuntime(.mac, for: target)
        settings.setRuntime(.mac, for: target)
        XCTAssertEqual(settings.pathsWithoutContainer, [target.path])
        XCTAssertFalse(settings.usesContainer(target))
        settings.setRuntime(.container, for: target)
        XCTAssertTrue(settings.usesContainer(target))
        XCTAssertNil(settings.folderRuntime(path: target.path), "the runtime of the project needs no own selection")
    }

    func testTheSwitchOfAProjectTurnsOffTheContainersOfAllItsFolders() throws {
        let project = Sample.project("app", worktrees: [Sample.worktree("a", project: "app")])
        let other = Sample.worktree("b", project: "other")
        var settings = try JSONDecoder().decode(AppSettings.self, from: Data("{}".utf8))
        settings.setRuntime(.mac, projectPath: project.path)
        XCTAssertEqual(settings.runtime(projectPath: project.path), .mac)
        XCTAssertFalse(settings.usesContainer(project.mainCheckout))
        XCTAssertFalse(settings.usesContainer(project.worktrees[0]))
        XCTAssertTrue(settings.usesContainer(other))
        settings.setRuntime(.container, projectPath: project.path)
        XCTAssertTrue(settings.usesContainer(project.worktrees[0]))
    }

    func testANewDefaultAppliesOnlyToNewWorktrees() {
        let onMac = Sample.worktree("a", project: "app")
        let project = Sample.project("app", worktrees: [onMac])
        var settings = AppSettings.defaults
        settings.setRuntime(.mac, for: onMac)
        settings.setDefaultRuntime(.mac, for: project)
        XCTAssertEqual(settings.runtime(project.mainCheckout), .container)
        XCTAssertEqual(settings.runtime(onMac), .mac)
        XCTAssertEqual(settings.runtime(Sample.worktree("new", project: "app")), .mac)
        settings.setDefaultRuntime(.vm, for: project)
        XCTAssertEqual(settings.runtime(project.mainCheckout), .container)
        XCTAssertEqual(settings.runtime(onMac), .mac)
    }

    func testAProjectCanRunInAVMAndAFolderOfItOnTheMac() throws {
        let worktree = Sample.worktree("a", project: "app")
        let project = Sample.project("app", worktrees: [worktree])
        var settings = try JSONDecoder().decode(AppSettings.self, from: Data("{}".utf8))
        settings.setRuntime(.mac, projectPath: project.path)
        settings.setRuntime(.vm, projectPath: project.path)
        XCTAssertEqual(settings.projectsWithoutContainer, [])
        XCTAssertEqual(settings.runtime(project.mainCheckout), .vm)
        XCTAssertFalse(settings.usesContainer(worktree))
        settings.setRuntime(.mac, for: worktree)
        XCTAssertEqual(settings.runtime(worktree), .mac)
        XCTAssertEqual(settings.runtime(projectPath: project.path), .vm)
        settings.setRuntime(.container, for: worktree)
        XCTAssertEqual(settings.pathsWithoutContainer, [])
        XCTAssertEqual(settings.pathsInContainer, [worktree.path])
        XCTAssertEqual(settings.runtime(worktree), .container)
        settings.setRuntime(.mac, projectPath: project.path)
        settings.setRuntime(.vm, for: project.mainCheckout)
        XCTAssertEqual(settings.runtime(project.mainCheckout), .vm)
        XCTAssertEqual(settings.runtime(worktree), .container, "the own selection of a folder stays")
        XCTAssertEqual(FolderRuntime.allCases.map(\.title), ["Mac", "Container", "VM"])
        XCTAssertTrue(settings.vmFirewall(projectPath: project.path), "on by default")
        settings.setVMFirewall(false, projectPath: project.path)
        XCTAssertFalse(settings.vmFirewall(projectPath: project.path))
    }

    func testAFolderUpdatesAfterAFetchOnlyWithoutChangedFiles() throws {
        var settings = try JSONDecoder().decode(AppSettings.self, from: Data("{}".utf8))
        XCTAssertTrue(settings.updatesAfterFetch("/ws/a", changedFiles: 0), "on by default")
        XCTAssertFalse(settings.updatesAfterFetch("/ws/a", changedFiles: 2))
        XCTAssertFalse(settings.updatesAfterFetch("/ws/a", changedFiles: nil), "git could not count the files")
        settings.setUpdatesAutomatically(false, path: "/ws/b")
        XCTAssertFalse(settings.updatesAfterFetch("/ws/b", changedFiles: 0))
        settings.setUpdatesAutomatically(true, path: "/ws/a")
        XCTAssertEqual(settings.autoUpdatePaths, ["/ws/a"], "older versions read the switch")
        settings.autoUpdateBranches = true
        XCTAssertTrue(settings.updatesAfterFetch("/ws/b", changedFiles: 2))
    }

    func testGitShowsTheNumberOfChangedFilesAndOfCommitsNotPushed() {
        XCTAssertEqual(WorkView.history.counts(changedFiles: 3, unpushed: 0), "(3)")
        XCTAssertNil(WorkView.history.counts(changedFiles: 0, unpushed: 0))
        XCTAssertNil(WorkView.editor.counts(changedFiles: 3, unpushed: 2))
        XCTAssertEqual(WorkView.history.counts(changedFiles: 250, unpushed: 0), "(99+)")
        XCTAssertEqual(WorkView.history.counts(changedFiles: 3, unpushed: 1), "(3) 1↑")
        XCTAssertEqual(WorkView.history.counts(changedFiles: 0, unpushed: 2), "2↑")
    }

    func testAProjectShowsOnlyOverviewOrGit() {
        XCTAssertEqual(WorkView.shown(picked: .history, default: .editor, isProject: true), .history)
        XCTAssertEqual(WorkView.shown(picked: nil, default: .editor, isProject: true), .overview)
        XCTAssertEqual(WorkView.shown(picked: .terminal, default: nil, isProject: true), .overview)
        XCTAssertEqual(WorkView.shown(picked: .terminal, default: .editor, isProject: false), .terminal)
        XCTAssertEqual(WorkView.shown(picked: nil, default: .overview, isProject: false), .overview)
        XCTAssertEqual(WorkView.shown(picked: nil, default: nil, isProject: false), .editor)
    }

    func testAFolderThatDoesNotRunShowsOverview() {
        XCTAssertEqual(WorkView.defaultView(setting: .terminal, runs: false), .overview)
        XCTAssertEqual(WorkView.defaultView(setting: .terminal, runs: true), .terminal)
        XCTAssertNil(WorkView.defaultView(setting: nil, runs: true))
        XCTAssertEqual(WorkView.defaultView(setting: .editor, runs: true, staysOnOverview: true), .overview)
    }

    func testTabsOfAWorktreeAndOfAProject() {
        XCTAssertEqual(WorkView.tabs(isProject: false), [.overview, .editor, .terminal, .history, .github])
        XCTAssertEqual(WorkView.tabs(isProject: true), [.overview, .history])
        let tabs = WorkView.tabs(isProject: false)
        XCTAssertEqual(tabs.map { $0.shortcutNumber(in: tabs) }, [1, 2, 3, 4, 5])
        XCTAssertEqual(WorkView.history.shortcutNumber(in: WorkView.tabs(isProject: true)), 2)
        XCTAssertNil(WorkView.network.shortcutNumber(in: tabs))
    }

    func testAFolderInAVMHasTheVMTabAfterVSCode() {
        XCTAssertEqual(WorkView.tabs(isProject: false, vm: true), [.overview, .editor, .vm, .terminal, .history, .github])
        XCTAssertEqual(WorkView.vm.shortcutNumber(in: WorkView.tabs(isProject: false, vm: true)), 3)
        XCTAssertEqual(WorkView.github.shortcutNumber(in: WorkView.tabs(isProject: false, vm: true)), 6)
        XCTAssertNil(WorkView.vm.shortcutNumber(in: WorkView.tabs(isProject: false)))
    }

    func testHiddenViewsLoseTheirTabAndShowAnotherView() throws {
        let hidden: [WorkView] = [.editor, .history]
        XCTAssertEqual(WorkView.tabs(isProject: false, hidden: hidden), [.overview, .terminal, .github])
        XCTAssertEqual(WorkView.tabs(isProject: true, hidden: hidden), [.overview])
        XCTAssertEqual(WorkView.shown(picked: nil, default: nil, isProject: false, hidden: hidden), .terminal)
        XCTAssertEqual(WorkView.shown(picked: nil, default: .editor, isProject: false, hidden: [.editor, .terminal]), .overview)
        // A link in a card still opens a hidden view.
        XCTAssertEqual(WorkView.shown(picked: .history, default: nil, isProject: false, hidden: hidden), .history)
        XCTAssertEqual(WorkView.shown(picked: .history, default: nil, isProject: true, hidden: hidden), .history)

        var settings = AppSettings.defaults
        settings.hiddenViews = [.github]
        let data = try JSONEncoder().encode(settings)
        XCTAssertEqual(try JSONDecoder().decode(AppSettings.self, from: data).hiddenViews, [.github])
        XCTAssertEqual(try JSONDecoder().decode(AppSettings.self, from: Data(#"{"hiddenViews":["future"]}"#.utf8)).hiddenViews, [])
    }

    func testTheUserMovesTheViews() throws {
        var settings = AppSettings.defaults
        XCTAssertEqual(settings.orderedViews, [.editor, .terminal, .history, .github])
        settings.moveView(.github, before: .editor)
        settings.moveView(.editor, before: nil)
        settings.moveView(.history, before: .history)
        XCTAssertEqual(settings.orderedViews, [.github, .terminal, .history, .editor])
        XCTAssertEqual(WorkView.tabs(isProject: false, vm: true, hidden: [.terminal], order: settings.orderedViews),
                       [.overview, .github, .history, .editor, .vm])
        XCTAssertEqual(WorkView.tabs(isProject: false, group: true, order: settings.orderedViews), [.overview, .terminal, .editor])

        let saved = try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(settings))
        XCTAssertEqual(saved.orderedViews, settings.orderedViews)
        settings.viewOrder = [.github]
        XCTAssertEqual(settings.orderedViews, [.github, .editor, .terminal, .history])
    }

    func testStandardStoreIsInApplicationSupport() {
        XCTAssertTrue(SettingsStore.standard().fileURL.path.hasSuffix("CodeGrail/settings.json"))
    }

    func testVMImageIsTheStandardUntilTheProjectSelectsOne() throws {
        var settings = try JSONDecoder().decode(AppSettings.self, from: Data("{}".utf8))
        XCTAssertEqual(settings.vmImage(projectPath: "/p"), .standard)
        let xcode = VMImage(version: .goldenGate, edition: .xcode)
        settings.setVMImage(xcode, projectPath: "/p")
        XCTAssertEqual(settings.vmImage(projectPath: "/p"), xcode)
        XCTAssertEqual(settings.vmImage(projectPath: "/other"), .standard)
        settings.setVMImage(.standard, projectPath: "/p")
        XCTAssertEqual(settings.vmImages, [:])
    }

    func testLinuxSystemIsTheStandardUntilTheProjectSelectsOne() throws {
        var settings = try JSONDecoder().decode(AppSettings.self, from: Data(#"{"linuxSystems":{"/new":"future-1"}}"#.utf8))
        XCTAssertEqual(settings.linuxSystem(projectPath: "/new"), .standard)
        settings.setLinuxSystem(.ubuntu2404, projectPath: "/p")
        XCTAssertEqual(settings.linuxSystem(projectPath: "/p"), .ubuntu2404)
        settings.setLinuxSystem(.standard, projectPath: "/p")
        XCTAssertNil(settings.linuxSystems["/p"])
    }
}
