import AppKit
import SwiftUI
import WorkspaceCore

/// The state of one worktree at a glance. The header has the branch, and a row with **Fetch**, **Push**, and the main branch card. **Update Automatically** is at the top right.
/// Below it, cards show the git history and the changed files, and then the container and the network.
/// A folder without a container has no network card.
struct OverviewView: View {
    @Environment(\.theme) private var theme
    @Environment(AppModel.self) private var model
    let target: EditorTarget
    @State private var connections: [NetworkConnection] = []
    @State private var historyMessage: String?
    /// `false` while the page shows the lists of the last time. **Reset** must not ask with an old list of files.
    @State private var isLoaded = false
    @State private var isSyncing = false

    private var content: OverviewContent { model.overviews[target.path] }

    var body: some View {
        CardPage {
            header
            Grid(horizontalSpacing: 20, verticalSpacing: 20) {
                GridRow {
                    HistoryCard(branch: target.branch, commits: content.commits, message: historyMessage, open: { hash in
                        model.terminals.showGit(path: target.path, commit: hash)
                    }, showAll: {
                        model.terminals.showGit(path: target.path, commit: nil)
                    })
                    ChangesCard(files: content.files, mainStatus: content.mainStatus) { file in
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
                                projectRuntime: model.settings.runtime(projectPath: target.projectPath),
                                folderPath: target.path) { model.setRuntime($0, for: target) }
                        .gridCellColumns(2)
                }
                GridRow {
                    // On the Mac, the app sees no network of the folder: the firewall is in the container.
                    if model.settings.usesContainer(target) {
                        ContainerCard(target: target)
                        NetworkCard(connections: model.settings.containerSettings(projectPath: target.projectPath).firewallEnabled ? connections : nil) {
                            model.terminals.showNetwork(path: target.path, default: model.defaultView(for: target.path))
                        }
                        .frame(width: 400)
                    } else {
                        ContainerCard(target: target).gridCellColumns(2)
                    }
                }
            }
        }
        .readsHistory(of: target.path, runner: model.runner, into: model.overviewCommits(target.path), message: $historyMessage)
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
        let mainStatus = await model.gitSync.mainStatus(of: target)
        await model.refreshSync(of: target)
        let files = (try? await WorkingChanges(runner: model.runner).files(in: target.path)) ?? []
        model.updateOverview(target.path) {
            $0.mainStatus = mainStatus
            $0.files = files
        }
        isLoaded = true
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 16) {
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
                    if let remote = model.snapshot?.projects.first(where: { $0.path == target.projectPath })?.remote {
                        RemoteLine(remote: remote)
                    }
                }
                Spacer(minLength: 16)
                if target.branch != nil { updateToggle.frame(maxWidth: 360, alignment: .trailing) }
            }
            // One row of actions under the name, so the header uses the full width.
            HStack(spacing: 12) {
                FetchButton(target: target) { await reloadChanges() }
                if target.branch != nil { PushButton(target: target) }
                if let mainStatus = content.mainStatus {
                    MainSyncButtons(target: target, status: mainStatus, isSyncing: $isSyncing) { await reloadChanges() }
                        .disabled(!isLoaded)
                }
                ActionCardButton(systemImage: "square.grid.3x3.square", title: "Folder Sizes", detail: "See what uses the disk space") {
                    model.folderSizesPath = target.path
                }
            }
        }
        .padding(.horizontal, 4)
        .padding(.bottom, 8)
    }

    private var updateToggle: some View {
        Toggle(isOn: Binding(
            get: { model.settings.updatesAutomatically(target.path) },
            set: { model.settings.setUpdatesAutomatically($0, path: target.path) })) {
            VStack(alignment: .leading, spacing: 1) {
                Text("Update Automatically").font(.headline)
                Text("After each fetch, move the branch and its files to the newest commit of the remote. Only when there are no changed files and no own commits.")
                    .font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .toggleStyle(.checkbox)
        .help("After each fetch, move the branch forward to its upstream branch when no file is changed and the branch has no own commits")
    }
}
