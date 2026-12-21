import AppKit
import SwiftUI
import WorkspaceCore

@main
struct CodeGrailApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var model: AppModel

    init() {
        // Before the model loads the settings from the new folder.
        AppFolders.moveOldData()
        _model = State(initialValue: AppModel())
    }

    var body: some Scene {
        Window("Code Grail", id: "main") {
            ContentView()
                .environment(model)
                .theme(model.settings.theme, appearance: model.settings.appearance,
                       terminalMatchesApp: model.settings.terminalMatchesApp)
                .onAppear { appDelegate.model = model }
                .onOpenURL { model.open($0) }
        }
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("New Container Terminal") { model.openTerminal(.container) }
                    .keyboardShortcut("t", modifiers: .command)
                    .disabled(model.selectedTarget.map { model.settings.runtime($0) == .mac } ?? true)
                Button("New Mac Terminal") { model.openTerminal(model.macTerminal) }
                    .keyboardShortcut("t", modifiers: [.command, .shift])
                    .disabled(model.selectedTarget == nil || model.macTerminal == nil)
                Button("Split Terminal Right") { model.splitTerminal(down: false) }
                    .keyboardShortcut("d", modifiers: .command)
                    .disabled(model.selectedTarget == nil)
                Button("Split Terminal Down") { model.splitTerminal(down: true) }
                    .keyboardShortcut("d", modifiers: [.command, .shift])
                    .disabled(model.selectedTarget == nil)
                // ⌥⌘1 to ⌥⌘5: the command buttons of the folder, by their place.
                let commands = model.selectedCommands
                if !commands.isEmpty { Divider() }
                ForEach(Array(commands.enumerated()), id: \.offset) { index, command in
                    Button("Run \(command.title)") { model.runSelectedCommand(command) }
                        .keyboardShortcut(KeyEquivalent(Character(String(index + 1))), modifiers: [.command, .option])
                }
            }
            // Replaces the text find commands, so that ⌘F reaches the filter fields.
            CommandGroup(replacing: .textEditing) {
                Button("Find") {
                    model.findRequests[FindTarget.of(sidebarFocused: model.sidebarFocused, shownView: model.shownView), default: 0] += 1
                }
                .keyboardShortcut("f", modifiers: .command)
            }
            CommandGroup(after: .toolbar) {
                // ⌘1 to ⌘6: the views at the top of the window, by their place. A project page has only Overview ⌘1 and Git ⌘2.
                let tabs = model.tabs
                ForEach(tabs, id: \.self) { view in
                    Button("Show \(view.title)") { model.show(view) }
                        .keyboardShortcut(KeyEquivalent(Character(String(view.shortcutNumber(in: tabs) ?? 0))), modifiers: .command)
                        .disabled(!model.canShow(view))
                }
                Button("Open Quickly…") { model.showsQuickOpen = true }
                    .keyboardShortcut("g", modifiers: .command)
                    .disabled(model.snapshot == nil)
                Divider()
                Button("Show Network") {
                    if let path = model.selectedTarget?.path { model.terminals.showNetwork(path: path, default: model.defaultView(for: path)) }
                }
                .keyboardShortcut("n", modifiers: [.command, .shift])
                .disabled(model.selectedTarget == nil)
            }
            CommandGroup(before: .help) {
                Button("Ask Claude…") { model.askClaude(problem: nil) }
            }
            CommandGroup(replacing: .appSettings) {
                Button("Settings…") { model.showSettings() }
                    .keyboardShortcut(",", modifiers: .command)
                Button("Check Requirements…") {
                    model.showsPrerequisites = true
                    Task { await model.checkPrerequisites() }
                }
            }
        }
    }
}

/// Stops all editor containers before the app quits.
final class AppDelegate: NSObject, NSApplicationDelegate {
    var model: AppModel?

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard let model else { return .terminateNow }
        Task { @MainActor in
            await model.stopAllEditors()
            sender.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}
