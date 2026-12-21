import SwiftUI
import WorkspaceCore

/// The settings of the app, as a page of the main window.
struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    @State private var newGitToken = ""

    var body: some View {
        @Bindable var model = model
        GeometryReader { geometry in
        Form {
            Section("Workspace") {
                LabeledContent("Folder") {
                    Text(model.settings.workspaceRootPath ?? "None").foregroundStyle(.secondary)
                }
                Button("Select Workspace Folder…") { model.chooseWorkspaceRoot() }
            }

            Section {
                Toggle("Read-only root file system", isOn: $model.settings.readOnlyRoot)
                Stepper("CPUs: \(model.settings.cpus)", value: $model.settings.cpus, in: 1...16)
                Stepper("Memory: \(model.settings.memoryGB) GB", value: $model.settings.memoryGB, in: AppSettings.memoryRangeGB)
                    .help("The memory of each container and VM. The Sandbox card of a project can give the project a different value.")
                TextField("Forwarded ports", text: Binding(
                    get: { model.settings.forwardedPorts.map(String.init).joined(separator: ", ") },
                    set: { model.settings.forwardedPorts = $0.split(separator: ",").compactMap { Int($0.trimmingCharacters(in: .whitespaces)) } }
                ), prompt: Text("3000, 5173"))
            } header: {
                Text("Containers")
            } footer: {
                Text("Changes apply when an editor starts again. Network Access in the Sandbox card of a project sets the hosts that its containers and VMs can reach. The forwarded ports add to forwardPorts in .devcontainer/devcontainer.json.")
            }

            Section {
                ForEach(WorkView.hideable, id: \.self) { view in
                    Toggle(view.title, isOn: Binding(
                        get: { !model.settings.hiddenViews.contains(view) },
                        set: { shown in
                            model.settings.hiddenViews.removeAll { $0 == view }
                            guard !shown else { return }
                            model.settings.hiddenViews.append(view)
                            // The folders that show the view go back to their default view.
                            model.terminals.pickedViews = model.terminals.pickedViews.filter { $0.value != view }
                        }))
                }
            } header: {
                Text("Views")
            } footer: {
                Text("A view that is off has no place at the top of the window and no shortcut. A link in a card still opens it. Overview and Terminal stay.")
            }

            Section {
                Picker("Theme", selection: $model.settings.appearance) {
                    ForEach(AppAppearance.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                .help("Light, dark or retro, for the app, VS Code and the terminal")
                Picker("Accent color", selection: $model.settings.theme) {
                    ForEach(AppTheme.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                .disabled(model.settings.appearance == .retro)
                .help("The color of buttons, links and selected items. Retro has its own colors.")
                Picker("Terminal colors", selection: $model.settings.terminalMatchesApp) {
                    Text("Dark").tag(false)
                    Text("Same as the app").tag(true)
                }
                .help("Dark keeps the colors of your Ghostty settings, also when the app is light.")
            } header: {
                Text("Appearance")
            } footer: {
                Text("VS Code changes between light and dark at once. Retro applies to VS Code when an editor starts again.")
            }

            Section {
                Picker("Open projects in", selection: Binding(
                    get: { model.settings.defaultView ?? .editor },
                    set: { model.settings.defaultView = $0 })) {
                    ForEach(WorkView.openable.filter { !model.settings.hiddenViews.contains($0) }, id: \.self) { Text($0.title).tag($0) }
                }
                Toggle("Terminal tabs on the left", isOn: $model.settings.terminalTabsOnLeft)
                    .help("Show the tabs of the terminal in a column on the left, not in a bar at the top.")
                Picker("Terminal", selection: Binding(
                    get: { model.defaultTerminal },
                    set: { model.settings.defaultTerminal = $0.id })) {
                    ForEach(TerminalProfile.all(macShells: model.terminals.macShells), id: \.self) { Text($0.title).tag($0) }
                }
                .help("The shell that a new terminal tab runs: fish in the container, or a shell on the Mac. Installs and Ask Claude run in the shell on the Mac of this setting, else in fish.")
                Picker("Assistant in VS Code", selection: $model.settings.editorAssistant) {
                    ForEach(EditorAssistant.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                .help("Claude Code turns off the chat and the AI features that VS Code has built in, like Copilot.")
                Toggle("Update branches after each fetch", isOn: $model.settings.autoUpdateBranches)
                    .help("Moves each branch forward to its upstream branch when it has no own commits. The app fetches every 5 minutes.")
                Picker("Start when the app starts", selection: $model.settings.warmStartCount) {
                    Text("No editors").tag(0)
                    ForEach(1...AppSettings.maxRecentTargets, id: \.self) { count in
                        Text(count == 1 ? "The last used editor" : "The \(count) last used editors").tag(count)
                    }
                }
                Picker("Stop editors not in use after", selection: $model.settings.idleStopMinutes) {
                    Text("Never").tag(0)
                    ForEach([15, 30, 60, 120], id: \.self) { minutes in
                        Text("\(minutes) minutes").tag(minutes)
                    }
                }
            } header: {
                Text("Editors")
            } footer: {
                Text("The assistant applies when an editor starts again. The app stops an editor and its container terminals if you did not select them for this time. If you select it again, it starts again.")
            }

            Section {
                TextField("Git host", text: $model.settings.gitHost, prompt: Text("github.com"))
                if model.hasGitToken {
                    LabeledContent("Token") {
                        Button("Remove Token") { model.removeGitToken() }
                    }
                } else {
                    SecureField("Token", text: $newGitToken)
                    Button("Save Token in Keychain") {
                        model.saveGitToken(newGitToken)
                        newGitToken = ""
                    }
                    .disabled(newGitToken.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            } header: {
                Text("Git Push from Containers")
            } footer: {
                Text("Agents and the editor push over HTTPS with this token. If no token is saved, they use the token of the GitHub CLI sign-in, which can write to all your repositories. The agent can read the token. Save a token that can only write to the repositories that you work on. Changes apply when an editor starts again.")
            }

            Section {
                RepositoryLinkSetting()
            } header: {
                Text("Links from GitHub")
            } footer: {
                Text("Select Code Grail to open the links of Open with GitHub Desktop on github.com in this app. The browser then asks to open Code Grail.")
            }

            Section {
                Button("Rebuild Image") { model.rebuildImage() }
            } footer: {
                Text("Stops all editors and builds the container image again, for example to get a new Claude Code version.")
            }
        }
        .formStyle(.grouped)
        // The form fills the page, so the scroll bar is at its edge. The margins keep the rows 680 points wide.
        .contentMargins(.horizontal, max(0, (geometry.size.width - 680) / 2), for: .scrollContent)
        }
        .background(theme.page)
    }
}
