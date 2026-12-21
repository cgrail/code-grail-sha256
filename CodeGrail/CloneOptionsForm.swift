import SwiftUI
import WorkspaceCore

/// The options of a new project in **Clone from GitHub**: where it runs, if it starts by itself, its memory and
/// its updates. The **Sandbox** card and **Overview** of the project change them later.
struct CloneOptionsForm: View {
    @Environment(\.theme) private var theme
    @Binding var options: CloneOptions

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Picker("Sandbox", selection: $options.runtime) {
                Text("Container").tag(FolderRuntime.container)
                Text("macOS VM").tag(FolderRuntime.vm)
                Text("Mac").tag(FolderRuntime.mac)
            }
            .pickerStyle(.segmented)
            .help("Where VS Code and the terminal of the project run. It is also the default for new worktrees.")
            if options.runtime == .mac {
                Label("VS Code, the terminal and all programs in them run on the Mac without a container. They can read and change all your files.",
                      systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(theme.warning)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                let sandbox = options.runtime == .vm ? "VM" : "container"
                Toggle("Start the \(sandbox) when you select a folder", isOn: Binding(
                    get: { options.startsAutomaticallyShown }, set: { options.startsAutomatically = $0 }))
                    .help("Also when the app starts. A VM needs more memory and time, so this is off for VMs by default.")
                Stepper("Memory: \(options.memoryGB) GB", value: $options.memoryGB, in: AppSettings.memoryRangeGB)
                    .help("The memory of each \(sandbox) of the project.")
            }
            Toggle("Update Automatically", isOn: $options.updatesAutomatically)
                .help("After each fetch, the main checkout moves forward to its upstream branch when no file is changed.")
        }
    }
}
