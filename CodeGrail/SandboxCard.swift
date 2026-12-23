import SwiftUI
import WorkspaceCore

/// Where VS Code and the terminal of a folder or a group run, with `SandboxOptions` and `SandboxSettings` below.
/// The switch at the top right sets if the containers and VMs of the project start with a selection. `ContainerCard` has their memory.
struct SandboxCard: View {
    @Environment(AppModel.self) private var model
    /// The project of the firewall switch of its VMs.
    let projectPath: String
    let intro: String
    let selected: FolderRuntime
    /// On the overview of a folder: the runtime of its project, which the card marks.
    var projectRuntime: FolderRuntime?
    /// On the overview of a folder: the folder, for the ports of its container.
    var folderPath: String?
    let select: (FolderRuntime) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            CardHeader("Sandbox", systemImage: "lock.shield") {
                if selected != .mac { autoStart }
            }
            Text(intro)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            SandboxOptions(projectPath: projectPath, selected: selected, projectRuntime: projectRuntime, select: select)
            if selected != .mac {
                Divider()
                SandboxSettings(projectPath: projectPath, runtime: selected, folderPath: folderPath)
            }
        }
        .card()
    }

    /// If the containers or VMs of the project start when a folder is selected or the app starts.
    private var autoStart: some View {
        let sandbox = selected == .vm ? "VM" : "container"
        return Toggle("Start the \(sandbox) when you select a folder", isOn: Binding(
            get: { model.settings.startsAutomatically(projectPath: projectPath, runtime: selected) },
            set: { model.settings.setStartsAutomatically($0, projectPath: projectPath, runtime: selected) }))
            .help("Also when the app starts. When it is off, start the \(sandbox) with Start. A VM needs more memory and time, so this is off for VMs by default.")
    }
}
