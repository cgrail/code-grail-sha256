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
            if firewall, await MacFirewall.blocksIncoming(appPath: Bundle.main.bundlePath, runner: runner) {
                return setState(.macFirewallBlocks, for: target)
            }
            let ip = try await vms.boot(target, image: settings.vmImage(projectPath: target.projectPath), cpus: resources.cpus, memoryGB: resources.memoryGB, hostOnly: firewall,
                                        logPath: sessions[target.path]?.logPath ?? "/dev/null", report: report)
            if Task.isCancelled {
                // The stop came before the VM ran.
                if sessions[target.path] == nil { await vms.stop(name: name) }
                return
            }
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
            try await vms.startEditor(target, proxy: proxyAddress, editorSettings: settings.editorSettings, report: report)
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
        restartEditors(projectPath: projectPath, runtime: .vm)
    }

    /// Uses `image` for the VMs of a project. A VM keeps the image of its clone, so this deletes the VMs of the project.
    /// The VMs that ran start again from the new image.
    func setVMImage(_ image: VMImage, projectPath: String) {
        settings.setVMImage(image, projectPath: projectPath)
        guard let project = snapshot?.projects.first(where: { $0.path == projectPath }) else { return }
        let targets = [project.mainCheckout] + project.worktrees
        let running = targets.filter { sessions[$0.path].map { TartVM.isVM($0.containerName) } ?? false }
        Task {
            for target in running { await stopEditor(for: target) }
            await vms.delete(names: targets.map(TartVM.name(for:)))
            for target in running { openEditor(for: target) }
        }
    }
}
