import Foundation
import WorkspaceCore

/// The start of an editor in a macOS VM of Tart.
extension AppModel {
    func startVM(_ target: EditorTarget) async {
        let report = reporter(for: target.path)
        let name = TartVM.name(for: target)
        do {
            try proxy.start()
            try TartVM.writeToken(editorToken)
            let resources = settings.containerSettings(projectPath: target.projectPath)
            let ip = try await vms.start(target, cpus: resources.cpus, memoryGB: resources.memoryGB,
                                         logPath: sessions[target.path]?.logPath ?? "/dev/null", report: report)
            proxy.setRoute(name, port: TartVM.editorPort, host: ip)
            let url = ContainerSpec.editorURL(port: Int(EditorProxy.standardPort), basePath: "/" + name,
                                              token: editorToken, folder: target.path)
            await waitForEditor(url, of: target, name: "The VM") { [vms] in await vms.isRunning(name) }
        } catch {
            setState(.failed(error.localizedDescription), for: target)
        }
    }
}
