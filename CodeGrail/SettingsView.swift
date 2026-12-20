import SwiftUI
import WorkspaceCore

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @State private var newGitToken = ""

    var body: some View {
        @Bindable var model = model
        Form {
            Section("Workspace") {
                LabeledContent("Folder") {
                    Text(model.settings.workspaceRootPath ?? "None").foregroundStyle(.secondary)
                }
                Button("Select Workspace Folder…") { model.chooseWorkspaceRoot() }
            }

            Section {
                Toggle("Firewall: allow only listed hosts", isOn: $model.settings.firewallEnabled)
                Toggle("Read-only root file system", isOn: $model.settings.readOnlyRoot)
                Stepper("CPUs: \(model.settings.cpus)", value: $model.settings.cpus, in: 1...16)
                Stepper("Memory: \(model.settings.memoryGB) GB", value: $model.settings.memoryGB, in: 1...64)
                TextField("More allowed hosts", text: Binding(
                    get: { model.settings.extraAllowedHosts.joined(separator: ", ") },
                    set: { model.settings.extraAllowedHosts = ContainerEnvironment.hosts(in: $0) }),
                          prompt: Text("registry.npmjs.org, pypi.org"))
                TextField("Forwarded ports", text: Binding(
                    get: { model.settings.forwardedPorts.map(String.init).joined(separator: ", ") },
                    set: { model.settings.forwardedPorts = $0.split(separator: ",").compactMap { Int($0.trimmingCharacters(in: .whitespaces)) } }
                ), prompt: Text("3000, 5173"))
            } header: {
                Text("Containers")
            } footer: {
                Text("Changes apply when an editor starts again. Claude Code and the VS Code server hosts are always allowed. The forwarded ports add to forwardPorts in .devcontainer/devcontainer.json.")
            }

            Section {
                ForEach($model.settings.environments) { $environment in
                    VStack(alignment: .leading) {
                        HStack {
                            TextField("Name", text: $environment.name, prompt: Text("Python"))
                            Button("Remove", systemImage: "minus.circle") {
                                model.settings.environments.removeAll { $0.id == environment.id }
                            }
                            .labelStyle(.iconOnly)
                            .help("Remove the environment. Its projects use Default.")
                        }
                        Picker("Network", selection: $environment.network) {
                            ForEach(ContainerEnvironment.Network.allCases, id: \.self) { Text($0.title).tag($0) }
                        }
                        if environment.network == .allowedHosts {
                            TextField("Allowed hosts", text: Binding(
                                get: { environment.hosts.joined(separator: ", ") },
                                set: { environment.hosts = ContainerEnvironment.hosts(in: $0) }),
                                      prompt: Text("pypi.org, files.pythonhosted.org"))
                        }
                    }
                }
                Button("Add Environment") {
                    model.settings.environments.append(ContainerEnvironment(name: "Environment \(model.settings.environments.count + 1)"))
                }
            } header: {
                Text("Environments")
            } footer: {
                Text("Pick an environment for a project in the Container card of its folders. Allowed hosts add to the hosts above. Full turns the firewall off. Default uses the settings above.")
            }

            Section("Appearance") {
                Picker("Theme", selection: $model.settings.theme) {
                    ForEach(AppTheme.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                .help("The color of buttons, links and selected items")
            }

            Section {
                Picker("Open projects in", selection: Binding(
                    get: { model.settings.defaultView ?? .editor },
                    set: { model.settings.defaultView = $0 })) {
                    ForEach(WorkView.openable, id: \.self) { Text($0.title).tag($0) }
                }
                Picker("Terminal", selection: Binding(
                    get: { model.defaultTerminal },
                    set: { model.settings.defaultTerminal = $0.id })) {
                    ForEach(TerminalProfile.all(macShells: model.terminals.macShells), id: \.self) { Text($0.title).tag($0) }
                }
                .help("The shell that a new terminal tab runs: fish in the container, or a shell on the Mac.")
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
                Button("Rebuild Image") { model.rebuildImage() }
            } footer: {
                Text("Stops all editors and builds the container image again, for example to get a new Claude Code version.")
            }
        }
        .formStyle(.grouped)
        .frame(width: 480)
    }
}
