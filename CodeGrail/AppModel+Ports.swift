import AppKit
import WorkspaceCore

/// The forwarded ports of the containers: the servers that the relay in a container finds, and the ports that the user sets.
extension AppModel {
    /// Every 2 seconds, forwards the servers of each running container to the Mac,
    /// and opens the pages that programs in the container ask for with `xdg-open`.
    func watchPorts() {
        Task { [weak self] in
            while true {
                try? await Task.sleep(for: .seconds(2))
                guard let self else { return }
                await self.updatePorts()
            }
        }
    }

    private func updatePorts() async {
        var running: Set<String> = []
        for (path, session) in sessions {
            let name = session.containerName
            guard case .running = session.state, !TartVM.isVM(name), name != LocalEditor.routeName else { continue }
            running.insert(path)
            guard let address = await containerAddress(path: path, name: name),
                  let report = await containers.portReport(name: name),
                  sessions[path]?.containerName == name else { continue }
            let pinned = PortForwarding.pinned(in: path, mappings: settings.portMappings[path] ?? [],
                                               read: { try? String(contentsOfFile: $0, encoding: .utf8) })
            let plan = PortForwarding.plan(pinned: pinned, found: report.ports, current: sessions[path]?.ports ?? [],
                                           isFree: EditorSupport.isFree, freePort: EditorSupport.freePort)
            let ports = portForwarders.set(plan, address: address, owner: path)
            if sessions[path]?.ports != ports { sessions[path]?.ports = ports }
            let servers = report.reachable.intersection(ports.map(\.containerPort))
            if sessions[path]?.servers != servers { sessions[path]?.servers = servers }
            openPages(report.openRequests, path: path, forwards: ports)
        }
        portForwarders.keep(owners: running)
    }

    private func containerAddress(path: String, name: String) async -> String? {
        if let address = sessions[path]?.address { return address }
        let address = await containers.address(name: name)
        if sessions[path]?.containerName == name { sessions[path]?.address = address }
        return address
    }

    /// Opens the pages of servers in the container on the Mac. A page of a server that is not forwarded yet waits
    /// for some reports. Other addresses stay closed: a program in the container sends them.
    private func openPages(_ requests: [String], path: String, forwards: [PortForward]) {
        var pages = waitingPages[path] ?? [:]
        for request in requests { pages[request] = 5 }
        for (request, tries) in pages {
            switch ContainerPortReport.action(for: request, forwards: forwards) {
            case .open(let url):
                NSWorkspace.shared.open(url)
                pages[request] = nil
            case .wait: pages[request] = tries > 1 ? tries - 1 : nil
            case .ignore: pages[request] = nil
            }
        }
        waitingPages[path] = pages.isEmpty ? nil : pages
    }

    /// Opens a link that the user clicked in a terminal. In a container, a link to one of its servers,
    /// like `http://localhost:3000`, opens with the port on the Mac.
    func openTerminalLink(_ link: String, path: String, inContainer: Bool) {
        open(ContainerPortReport.terminalLink(link, forwards: inContainer ? sessions[path]?.ports ?? [] : nil), link: link, path: path)
    }

    /// Opens a link of VS Code, like a page that a program in its terminal opens with `$BROWSER`.
    /// In a container, a link to one of its servers opens with the port on the Mac.
    func openEditorLink(_ url: URL, editor: URL, path: String) {
        let name = sessions[path]?.containerName
        let inContainer = name.map { !TartVM.isVM($0) && $0 != LocalEditor.routeName } ?? false
        open(ContainerPortReport.editorLink(url, editor: editor, forwards: inContainer ? sessions[path]?.ports ?? [] : nil),
             link: url.absoluteString, path: path)
    }

    private func open(_ action: ContainerPortReport.OpenAction, link: String, path: String) {
        switch action {
        case .open(let url): NSWorkspace.shared.open(url)
        case .wait(let port): portNotice = PortNotice(link: link, path: path, port: port)
        case .ignore: break
        }
    }

    /// **Forward Port** in the bar of a link: forwards the port of the container also without a server that the relay finds,
    /// then opens the link.
    func forwardPort(of notice: PortNotice) {
        var mappings = settings.portMappings[notice.path] ?? []
        if !mappings.contains(where: { $0.containerPort == notice.port }) {
            mappings.append(PortMapping(containerPort: notice.port))
            settings.portMappings[notice.path] = mappings
        }
        waitingPages[notice.path, default: [:]][notice.link] = 5
        portNotice = nil
    }
}

/// A link in a container terminal to a port that is not forwarded. A bar offers to forward it.
struct PortNotice: Equatable {
    let link: String
    let path: String
    let port: Int
}
