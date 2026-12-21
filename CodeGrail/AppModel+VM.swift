import Foundation
import WorkspaceCore

/// The start of an editor in a macOS VM of Tart. With the firewall, the VM gets the host-only network
/// and reaches the internet only through a `HostFilterProxy` on the Mac.
extension AppModel {
    func startVM(_ target: EditorTarget) async {
        let report = reporter(for: target.path)
        let name = TartVM.name(for: target)
        do {
            try proxy.start()
            try TartVM.writeToken(editorToken)
            let resources = settings.containerSettings(projectPath: target.projectPath)
            let firewall = settings.vmFirewall(projectPath: target.projectPath)
            let ip = try await vms.boot(target, cpus: resources.cpus, memoryGB: resources.memoryGB, hostOnly: firewall,
                                        logPath: sessions[target.path]?.logPath ?? "/dev/null", report: report)
            vmProxies.removeValue(forKey: name)?.stop()
            var proxyAddress: (host: String, port: UInt16)?
            if firewall {
                guard let host = TartVM.hostAddress(vmIP: ip) else {
                    throw CocoaError(.featureUnsupported, userInfo: [NSLocalizedDescriptionKey: "The VM has the address \(ip). The firewall needs an IPv4 address."])
                }
                let filter = try HostFilterProxy(address: host, allowedHosts: TartVM.allowedHosts(settings: resources)) { host, allowed in
                    if !allowed { report(.output("The firewall blocked \(host).\n")) }
                }
                vmProxies[name] = filter
                proxyAddress = (host, filter.port)
            }
            try await vms.startEditor(target, proxy: proxyAddress, report: report)
            proxy.setRoute(name, port: TartVM.editorPort, host: ip)
            let url = ContainerSpec.editorURL(port: Int(EditorProxy.standardPort), basePath: "/" + name,
                                              token: editorToken, folder: target.path)
            await waitForEditor(url, of: target, name: "The VM") { [vms] in await vms.isRunning(name) }
        } catch TartError.notInstalled {
            setState(.missingTart, for: target)
        } catch {
            setState(.failed(error.localizedDescription), for: target)
        }
    }

    /// Turns the firewall of the VMs of a project on or off, and starts the VMs that run again, because the network is set at the boot.
    func setVMFirewall(_ on: Bool, projectPath: String) {
        settings.setVMFirewall(on, projectPath: projectPath)
        for (path, session) in sessions where TartVM.isVM(session.containerName) {
            guard let target = snapshot?.target(withPath: path), target.projectPath == projectPath else { continue }
            restartEditor(for: target)
        }
    }
}
