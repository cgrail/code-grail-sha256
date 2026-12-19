import AppKit
import SwiftUI
import WorkspaceCore

/// The state of one worktree at a glance, in cards. Git and the open buttons come first:
/// the branch, the history and the changes. The container and the network come below.
struct OverviewView: View {
    @Environment(AppModel.self) private var model
    let target: EditorTarget
    @State private var connections: [NetworkConnection] = []
    @State private var commits: [Commit] = []
    @State private var historyMessage: String?

    var body: some View {
        let session = model.sessions[target.path]
        CardPage {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 24) { title; Spacer(); openButtons }
                VStack(alignment: .leading, spacing: 16) { title; openButtons }
            }
            .card(padding: 24)
            HStack(alignment: .top, spacing: 20) {
                HistoryCard(branch: target.branch, commits: commits, message: historyMessage) {
                    model.terminals.pickedViews[target.path] = .history
                }
                ChangesCard(target: target)
            }
            ContainerCard(target: target,
                          blocked: model.settings.firewallEnabled ? connections.filter { !$0.isAllowed }.reduce(0) { $0 + $1.count } : nil)
            if let ports = session?.ports, !ports.isEmpty {
                HStack {
                    Text("Ports").font(.title3.weight(.semibold))
                    Spacer()
                    ForEach(ports) { port in
                        Button("Open localhost:\(port.hostPort)") {
                            if let url = URL(string: "http://localhost:\(port.hostPort)") { NSWorkspace.shared.open(url) }
                        }
                        .help("Port \(port.containerPort) in the container")
                    }
                }
                .card()
            }
            if session != nil, model.settings.firewallEnabled {
                NetworkCard(connections: connections) {
                    model.terminals.showNetwork(path: target.path, default: model.settings.defaultView)
                }
            }
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Refresh", systemImage: "arrow.clockwise") { Task { await model.refresh() } }
                    .help("Read the projects and worktrees again, and fetch all projects")
            }
        }
        .readsHistory(of: target.path, runner: model.runner, into: $commits, message: $historyMessage)
        .task(id: target.path) {
            while !Task.isCancelled {
                connections = await model.connections(path: target.path) ?? []
                try? await Task.sleep(for: .seconds(3))
            }
        }
    }

    private var openButtons: some View {
        HStack {
            ForEach(WorkView.openable, id: \.self) { view in
                Button { model.terminals.pickedViews[target.path] = view } label: {
                    if view == .editor {
                        // The brand rules of VS Code allow its blue icon, unchanged, with the words "Open in VS Code".
                        Label { Text("Open in VS Code") } icon: {
                            Image("VSCodeIcon").resizable().scaledToFit().frame(width: 14, height: 14)
                        }
                    } else {
                        Label("Open \(view.title)", systemImage: "terminal")
                    }
                }
            }
        }
        .controlSize(.large)
    }

    /// The name of the worktree, its branch and its folder.
    private var title: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Text(target.name).font(.largeTitle.weight(.bold))
                Label { Text(target.branch ?? "detached") } icon: { Image(systemName: "circle.fill").imageScale(.small) }
                    .foregroundStyle(.tint)
                    .chip(.accentColor)
                if let sync = model.branchSyncs[target.path], !sync.label.isEmpty {
                    Text(sync.label).chip().help("Commits behind and ahead of the upstream branch")
                }
            }
            HStack(spacing: 6) {
                Image(systemName: "folder")
                Text(target.path).lineLimit(1).truncationMode(.middle).textSelection(.enabled).help(target.path)
                CopyButton(text: target.path)
            }
            .font(.body.monospaced())
            .foregroundStyle(.secondary)
        }
    }
}
