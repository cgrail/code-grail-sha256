import Foundation
import WorkspaceCore

/// The start of an editor: in its container, or with VS Code on the Mac for a folder without a container.
/// The start in a VM is in `AppModel+VM.swift`.
extension AppModel {
    func start(_ target: EditorTarget) async {
        let report = reporter(for: target.path)
        do {
            try await containers.prepare(userID: getuid(), report: report)
            try proxy.start()

            guard let port = EditorSupport.freePort() else {
                throw CocoaError(.featureUnsupported, userInfo: [NSLocalizedDescriptionKey: "No free port found."])
            }
            let identity = await gitIdentity()
            let ports = PortForwarding.plan(
                ports: PortForwarding.ports(in: target.path, settings: settings.forwardedPorts,
                                            read: { try? String(contentsOfFile: $0, encoding: .utf8) }),
                isFree: EditorSupport.isFree, freePort: EditorSupport.freePort)
            sessions[target.path]?.ports = ports
            let spec = ContainerSpec(target: target, settings: settings.containerSettings(projectPath: target.projectPath), hostPort: port, token: editorToken,
                                     gitIdentity: identity, gitToken: await gitToken(),
                                     hostClaude: try EditorSupport.hostClaude(), proxyPort: Int(EditorProxy.standardPort), ports: ports)
            proxy.setRoute(spec.containerName, port: port)
            try await containers.start(spec, report: report)

            switch await containers.waitForEditor(spec, isReachable: { await EditorSupport.isReachable($0) },
                                                      report: report) {
            case .reachable:
                setState(.running(spec.editorURL), for: target)
            case .stopped:
                setState(.failed("The container stopped. The log shows its last output."), for: target)
            case .timedOut:
                setState(.failed("The editor did not answer in 5 minutes. The log shows the container output."), for: target)
            }
        } catch ContainerManagerError.notInstalled {
            setState(.missingContainerTool, for: target)
        } catch {
            setState(.failed(error.localizedDescription), for: target)
        }
    }

    /// Gives the start events to the session of `path` on the main thread, in their order.
    func reporter(for path: String) -> StartReport {
        { [weak self] event in
            DispatchQueue.main.async {
                MainActor.assumeIsolated { self?.handle(event, path: path) }
            }
        }
    }

    func handle(_ event: StartEvent, path: String) {
        // The session is gone when the user stopped the editor while it started.
        guard sessions[path] != nil else { return }
        switch event {
        case .step(let step):
            // A step can arrive after the start ended. It must not hide the result.
            if case .starting = sessions[path]?.state { sessions[path]?.state = .starting(step) }
        case .output(let text):
            sessions[path]?.log.append(text)
            if let file = sessions[path]?.logPath { LogFile.append(text, to: file) }
        case .containerOutput(let text):
            if let added = sessions[path]?.log.setContainerOutput(text), let file = sessions[path]?.logPath {
                LogFile.append(added, to: file)
            }
        }
    }

    func setState(_ state: EditorState, for target: EditorTarget) {
        // The session is gone when the user stopped the editor while it started.
        guard sessions[target.path] != nil else { return }
        sessions[target.path]?.state = state
    }

    func isFailed(_ state: EditorState) -> Bool {
        switch state {
        case .failed, .missingContainerTool, .missingTart, .macFirewallBlocks: return true
        case .starting, .running: return false
        }
    }

    /// Opens the folder in the one VS Code server on the Mac. It starts the server when it does not run.
    func startLocal(_ target: EditorTarget) async {
        let report = reporter(for: target.path)
        localEditor.onOutput = { [weak self] text in
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self else { return }
                    for (path, session) in self.sessions where session.containerName == LocalEditor.routeName {
                        self.handle(.output(text), path: path)
                    }
                }
            }
        }
        do {
            try proxy.start()
            let port = try localEditor.start(token: editorToken, editorSettings: settings.editorSettings)
            proxy.setRoute(LocalEditor.routeName, port: port)
            let url = ContainerSpec.editorURL(port: Int(EditorProxy.standardPort), basePath: "/" + LocalEditor.routeName,
                                              token: editorToken, folder: target.path)
            report(.step(.editor))
            await waitForEditor(url, of: target, name: "VS Code on the Mac") { [localEditor] in localEditor.isRunning }
        } catch {
            setState(.failed(error.localizedDescription), for: target)
        }
    }

    /// Waits for the editor page of `target`, then shows it. The first start downloads the VS Code server, so the wait is 5 minutes.
    func waitForEditor(_ url: URL, of target: EditorTarget, name: String, isRunning: () async -> Bool) async {
        let deadline = Date().addingTimeInterval(300)
        while !(await EditorSupport.isReachable(url)) {
            guard await isRunning() else {
                return setState(.failed("\(name) stopped. The log shows its output."), for: target)
            }
            guard Date() < deadline, sessions[target.path] != nil else {
                return setState(.failed("\(name) did not answer in 5 minutes. The log shows its output."), for: target)
            }
            try? await Task.sleep(for: .seconds(1))
        }
        setState(.running(url), for: target)
    }

    /// Stops VS Code on the Mac when no folder without a container is open.
    func stopLocalEditorIfUnused() async {
        guard !sessions.values.contains(where: { $0.containerName == LocalEditor.routeName }) else { return }
        proxy.setRoute(LocalEditor.routeName, port: nil)
        await localEditor.stop()
    }

    /// Runs `target` on the Mac, in a container or in a VM, and starts its editor again the new way.
    func setRuntime(_ runtime: FolderRuntime, for target: EditorTarget) {
        changeContainers(of: [target]) { $0.setRuntime(runtime, for: target) }
    }

    /// Runs all folders of `project` on the Mac, in containers or in VMs.
    func setRuntime(_ runtime: FolderRuntime, for project: Project) {
        changeContainers(of: [project.mainCheckout] + project.worktrees) { $0.setRuntime(runtime, projectPath: project.path) }
    }

    /// Changes the settings, then starts the editors of `targets` again the other way, when they ran or are selected.
    private func changeContainers(of targets: [EditorTarget], _ change: (inout AppSettings) -> Void) {
        let before = targets.map(settings.runtime)
        change(&settings)
        for (target, used) in zip(targets, before) where settings.runtime(target) != used {
            let reopens = sessions[target.path] != nil || (selectedPath == target.path && settings.startsAutomatically(target))
            Task {
                await stopEditor(for: target)
                if reopens { openEditor(for: target) }
            }
        }
    }
}
