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
    @State private var commits: [Commit] = []
    @State private var historyMessage: String?
    @State private var files: [ChangedFile] = []
    @State private var mainStatus: MainStatus?
    @State private var isSyncing = false
    @State private var isFetching = false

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
                }
                Spacer(minLength: 16)
                if target.branch != nil { updateToggle.frame(maxWidth: 360, alignment: .trailing) }
            }
            // One row of actions under the name, so the header uses the full width.
            HStack(spacing: 12) {
                Button { fetch() } label: {
                    // Counts the time since the last fetch up every second.
                    TimelineView(.periodic(from: .now, by: 1)) { context in
                        ActionCardLabel(systemImage: "arrow.clockwise", title: isFetching ? "Fetching…" : "Fetch",
                                        detail: fetchDetail(now: context.date), isBusy: isFetching)
                    }
                }
                .buttonStyle(.plain)
                .actionCard()
                .disabled(isFetching)
                .help("Fetch the project, and count the commits of the branch again")
                if target.branch != nil { PushButton(target: target) }
                if let mainStatus {
                    MainSyncButtons(target: target, status: mainStatus, isSyncing: $isSyncing) { await reloadChanges() }
                }
            }
        }
        .padding(.horizontal, 4)
        .padding(.bottom, 8)
    }

    private var updateToggle: some View {
        Toggle(isOn: Binding(
            get: { model.settings.autoUpdatePaths.contains(target.path) },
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

    /// For example "Last fetched 3 min. ago". Git writes the time of each fetch, also of a fetch in the terminal.
    private func fetchDetail(now: Date) -> String {
        guard let lastFetch = GitSync.lastFetch(projectPath: target.projectPath) else { return "Never fetched" }
        // A fetch of this second shows "now", not "in 0 sec.".
        let fetched = min(lastFetch, now)
        return "Last fetched " + fetched.formatted(.relative(presentation: .named, unitsStyle: .abbreviated))
    }

    private func fetch() {
        isFetching = true
        Task {
            do {
                try await model.gitSync.fetch(projectPath: target.projectPath)
            } catch {
                model.errorMessage = error.localizedDescription
            }
            await reloadChanges()
            isFetching = false
        }
    }
}
