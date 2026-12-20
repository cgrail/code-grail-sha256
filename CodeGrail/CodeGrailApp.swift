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
                .theme(model.settings.theme)
                .onAppear { appDelegate.model = model }
        }
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("New Container Terminal") { model.openTerminal(.container) }
                    .keyboardShortcut("t", modifiers: .command)
                    .disabled(model.selectedTarget == nil)
                Button("New Mac Terminal") { model.openTerminal(model.macTerminal) }
                    .keyboardShortcut("t", modifiers: [.command, .shift])
                    .disabled(model.selectedTarget == nil || model.macTerminal == nil)
                Button("Split Terminal Right") { model.splitTerminal(down: false) }
                    .keyboardShortcut("d", modifiers: .command)
                    .disabled(model.selectedTarget == nil)
                Button("Split Terminal Down") { model.splitTerminal(down: true) }
                    .keyboardShortcut("d", modifiers: [.command, .shift])
                    .disabled(model.selectedTarget == nil)
            }
            // Replaces the text find commands, so that ⌘F reaches the filter fields.
            CommandGroup(replacing: .textEditing) {
                Button("Find") {
                    model.findRequests[FindTarget.of(sidebarFocused: model.sidebarFocused, shownView: model.shownView), default: 0] += 1
                }
                .keyboardShortcut("f", modifiers: .command)
            }
            CommandGroup(after: .toolbar) {
                // ⌘1 to ⌘3: the first views at the top of the window. A project page has only Overview.
                ForEach(WorkView.tabs(isProject: false).filter { $0.shortcutNumber != nil }, id: \.self) { view in
                    Button("Show \(view.title)") { model.show(view) }
                        .keyboardShortcut(KeyEquivalent(Character(String(view.shortcutNumber ?? 0))), modifiers: .command)
                        .disabled(!model.canShow(view))
                }
                Button("Open Quickly…") { model.showsQuickOpen = true }
                    .keyboardShortcut("g", modifiers: .command)
                    .disabled(model.snapshot == nil)
                Divider()
                Button("Show Network") {
                    if let path = model.selectedTarget?.path { model.terminals.showNetwork(path: path, default: model.settings.defaultView) }
                }
                .keyboardShortcut("n", modifiers: [.command, .shift])
                .disabled(model.selectedTarget == nil)
                Button("Show Git") {
                    if let path = model.selectedTarget?.path {
                        model.terminals.pickedViews[path] = .history
                    } else if let project = model.selectedProject {
                        model.terminals.showProjectGit(path: project.path, commit: nil)
                    }
                }
                .keyboardShortcut("g", modifiers: [.command, .shift])
                .disabled(model.selectedTarget == nil && model.selectedProject == nil)
                Button("Show GitHub") {
                    if let path = model.selectedTarget?.path { model.terminals.pickedViews[path] = .github }
                }
                .keyboardShortcut("h", modifiers: [.command, .shift])
                .disabled(model.selectedTarget == nil)
            }
            CommandGroup(before: .help) {
                Button("Ask Claude…") { model.askClaude(problem: nil) }
            }
            CommandGroup(after: .appSettings) {
                Button("Check Requirements…") {
                    model.showsPrerequisites = true
                    Task { await model.checkPrerequisites() }
                }
            }
        }

        Settings {
            SettingsView()
                .environment(model)
                .theme(model.settings.theme)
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
