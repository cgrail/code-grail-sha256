import AppKit
import SwiftUI
import WorkspaceCore

/// The state of one worktree at a glance. The header has the branch, the open buttons and the main branch buttons.
/// Below it, cards show the git history and the changed files, and then the container and the network.
/// A folder without a container has no network card.
struct OverviewView: View {
    @Environment(\.theme) private var theme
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
                    HistoryCard(branch: target.branch, commits: commits, message: historyMessage, open: { hash in
                        model.terminals.showGit(path: target.path, commit: hash)
                    }, showAll: {
                        model.terminals.showGit(path: target.path, commit: nil)
                    })
                    ChangesCard(files: files, mainStatus: mainStatus) { file in
                        model.terminals.showGit(path: target.path, commit: WorkingChanges.id, file: file)
                    }
                    .frame(width: 400)
                }
                GridRow {
                    CommandsCard(target: target).gridCellColumns(2)
                }
                GridRow {
                    SandboxCard(projectPath: target.projectPath, intro: "Where VS Code, the terminal and the agents of this folder run. The other folders stay.",
                                selected: model.settings.runtime(target),
                                projectRuntime: model.settings.runtime(projectPath: target.projectPath)) { model.setRuntime($0, for: target) }
                        .gridCellColumns(2)
                }
                GridRow {
                    // On the Mac, the app sees no network of the folder: the firewall is in the container.
                    if model.settings.usesContainer(target) {
                        ContainerCard(target: target)
                        NetworkCard(connections: model.settings.containerSettings(projectPath: target.projectPath).firewallEnabled ? connections : nil, ports: session?.ports ?? []) {
                            model.terminals.showNetwork(path: target.path, default: model.settings.defaultView)
                        }
                        .frame(width: 400)
                    } else {
                        ContainerCard(target: target).gridCellColumns(2)
                    }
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
        await model.refreshSync(of: target)
        files = (try? await WorkingChanges(runner: model.runner).files(in: target.path)) ?? []
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 16) {
            PageIcon(systemImage: target.kind == .mainCheckout ? "folder" : "arrow.triangle.branch")
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 12) {
                    Text(target.name).font(.largeTitle.weight(.bold)).lineLimit(1)
                    Label(target.branch ?? "detached", systemImage: "arrow.triangle.branch")
                        .foregroundStyle(.tint)
                        .padding(.horizontal, 4)
                        .chip(theme.accent)
                }
                FolderLine(path: target.path)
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
                if target.branch != nil {
                    Toggle("Update Automatically", isOn: Binding(
                        get: { model.settings.autoUpdatePaths.contains(target.path) },
                        set: { model.settings.setUpdatesAutomatically($0, path: target.path) }))
                        .toggleStyle(.checkbox)
                        .controlSize(.regular)
                        .help("After each fetch, move the branch forward to its upstream branch when no file is changed and the branch has no own commits")
                }
                if target.branch != nil { PushButton(target: target) }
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
        ForEach(WorkView.openable.filter { !model.settings.hiddenViews.contains($0) }, id: \.self) { view in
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
