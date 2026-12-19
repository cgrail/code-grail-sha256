import AppKit
import SwiftUI
import WorkspaceCore

/// The state of one worktree at a glance. The header has the branch, the open buttons and the main branch buttons.
/// Below it, cards show the git history and the changed files, and then the container and the network.
struct OverviewView: View {
    @Environment(AppModel.self) private var model
    let target: EditorTarget
    @State private var connections: [NetworkConnection] = []
    @State private var commits: [Commit] = []
    @State private var historyMessage: String?
    @State private var files: [ChangedFile] = []
    @State private var mainStatus: MainStatus?
    @State private var isSyncing = false

    var body: some View {
        let session = model.sessions[target.path]
        CardPage {
            header
            Grid(horizontalSpacing: 20, verticalSpacing: 20) {
                GridRow {
                    HistoryCard(branch: target.branch, commits: commits, message: historyMessage) {
                        model.terminals.pickedViews[target.path] = .history
                    }
                    ChangesCard(files: files, mainStatus: mainStatus) {
                        model.terminals.pickedViews[target.path] = .history
                    }
                    .frame(width: 400)
                }
                GridRow {
                    ContainerCard(target: target)
                    NetworkCard(connections: model.settings.firewallEnabled ? connections : nil, ports: session?.ports ?? []) {
                        model.terminals.showNetwork(path: target.path, default: model.settings.defaultView)
                    }
                    .frame(width: 400)
                }
            }
        }
        .readsHistory(of: target.path, runner: model.runner, into: $commits, message: $historyMessage)
        .task(id: target.path) {
            // The container can commit or change files at any time.
            while !Task.isCancelled {
                if !isSyncing { await reloadChanges() }
                try? await Task.sleep(for: .seconds(5))
            }
        }
        .task(id: target.path) {
            while !Task.isCancelled {
                connections = await model.connections(path: target.path) ?? []
                try? await Task.sleep(for: .seconds(3))
            }
        }
    }

    private func reloadChanges() async {
        mainStatus = await model.gitSync.mainStatus(of: target)
        files = (try? await WorkingChanges(runner: model.runner).files(in: target.path)) ?? []
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 16) {
            Image(systemName: target.kind == .mainCheckout ? "folder" : "arrow.triangle.branch")
                .font(.system(size: 26, weight: .medium))
                .foregroundStyle(.white)
                .frame(width: 56, height: 56)
                .background(Color.accentColor.gradient, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 12) {
                    Text(target.name).font(.largeTitle.weight(.bold)).lineLimit(1)
                    Label(target.branch ?? "detached", systemImage: "arrow.triangle.branch")
                        .foregroundStyle(.tint)
                        .padding(.horizontal, 4)
                        .chip(.accentColor)
                }
                HStack(spacing: 6) {
                    Image(systemName: "folder")
                    Text(target.path).lineLimit(1).truncationMode(.middle).textSelection(.enabled).help(target.path)
                    Button("Show in Finder", systemImage: "arrow.up.forward.square") {
                        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: target.path)])
                    }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
                    .help("Show the folder in the Finder")
                }
                .foregroundStyle(.secondary)
                if let mainStatus {
                    Label {
                        Text(mainStatus.sync.summary + " · " + mainStatus.main)
                    } icon: {
                        Image(systemName: "arrow.triangle.2.circlepath").foregroundStyle(.tint)
                    }
                    .foregroundStyle(.secondary)
                    .help("Commits of the branch that \(mainStatus.main) does not have, and the other way around")
                }
            }
            Spacer(minLength: 16)
            VStack(alignment: .trailing, spacing: 12) {
                HStack {
                    openButtons
                    Button("Refresh", systemImage: "arrow.clockwise") { Task { await model.refresh() } }
                        .labelStyle(.iconOnly)
                        .buttonBorderShape(.circle)
                        .help("Read the projects and worktrees again, and fetch all projects")
                }
                .buttonBorderShape(.capsule)
                if let mainStatus {
                    MainSyncButtons(target: target, status: mainStatus, isSyncing: $isSyncing) { await reloadChanges() }
                }
            }
            .controlSize(.large)
        }
        .padding(.horizontal, 4)
        .padding(.bottom, 8)
    }

    private var openButtons: some View {
        ForEach(WorkView.openable, id: \.self) { view in
            Button { model.terminals.pickedViews[target.path] = view } label: {
                if view == .editor {
                    // The brand rules of VS Code allow its blue icon, unchanged, with the words "Open in VS Code".
                    Label { Text("Open in VS Code") } icon: {
                        Image("VSCodeIcon").resizable().scaledToFit().frame(width: 16, height: 16)
                    }
                } else {
                    Label("Open \(view.title)", systemImage: "terminal")
                }
            }
        }
    }
}
