import Foundation
import WorkspaceCore

/// State of the editor for one target.
enum EditorState: Equatable {
    case starting(StartStep)
    case running(URL)
    case failed(String)
    /// The `container` tool of Apple is not installed on the Mac.
    case missingContainerTool
    /// Tart is not installed on the Mac, so a VM cannot start.
    case missingTart
    /// The firewall of the Mac blocks incoming connections to the app, so a VM with its firewall cannot reach the proxy of the app.
    case macFirewallBlocks
}

struct EditorSession: Equatable {
    let containerName: String
    var state: EditorState
    let startedAt = Date()
    /// The output of the start, so that the user can see what takes long or what failed.
    var log = StartLog()
    /// The same output in a file that a terminal shows.
    let logPath: String
    /// Ports of servers in the container that the Mac reaches on 127.0.0.1.
    var ports: [PortForward] = []
    /// The ports of the container in `ports` with a server that answers now. The others wait for their server.
    var servers: Set<Int> = []
    /// The forwarded ports that a browser can open now.
    var openPorts: [PortForward] { ports.filter { servers.contains($0.containerPort) } }
    /// The address of the container in the network of the Mac. The forwarded ports connect to it.
    var address: String?
}
