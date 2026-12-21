import AppKit
import SwiftUI
import WorkspaceCore

/// The **VM** tab of a folder in a macOS VM. **Open Screen** shows the desktop of the VM in Screen Sharing.
struct VMScreenView: View {
    @Environment(AppModel.self) private var model
    let target: EditorTarget
    @State private var opening = false

    var body: some View {
        let session = model.sessions[target.path]
        let running = if case .running = session?.state { true } else { false }
        ContentUnavailableView {
            Label("Screen of the VM", systemImage: "macwindow")
        } description: {
            if model.settings.runtime(target) != .vm {
                Text("This folder does not run in a VM. Select **macOS VM** in the **Sandbox** card of its project.")
            } else if running {
                Text("Screen Sharing shows the macOS desktop of the VM in its own window. The user and the password are \(TartVM.user).")
            } else {
                Text("The VM does not run. Start it to see its screen.")
            }
        } actions: {
            if model.settings.runtime(target) == .vm {
                if running {
                    Button("Open Screen", systemImage: "macwindow") { open() }
                        .disabled(opening)
                } else if session == nil {
                    Button("Start VM", systemImage: "play.fill") { model.restartEditor(for: target) }
                }
            }
        }
        .background(.background)
    }

    private func open() {
        opening = true
        Task {
            defer { opening = false }
            guard let ip = await model.vms.ip(name: TartVM.name(for: target)), let url = TartVM.screenURL(ip: ip) else {
                model.errorMessage = "The VM has no IP address. Restart the VM and try again."
                return
            }
            NSWorkspace.shared.open(url)
        }
    }
}
