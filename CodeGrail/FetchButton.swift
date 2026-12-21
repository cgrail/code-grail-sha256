import SwiftUI
import WorkspaceCore

/// **Fetch** for the project of `target`, with the time of the last fetch under it.
struct FetchButton: View {
    @Environment(AppModel.self) private var model
    let target: EditorTarget
    /// Reads the status again after the fetch.
    let reload: () async -> Void
    @State private var isFetching = false

    var body: some View {
        // Counts the time since the last fetch up every second.
        TimelineView(.periodic(from: .now, by: 1)) { context in
            ActionCardButton(systemImage: "arrow.clockwise", title: isFetching ? "Fetching…" : "Fetch",
                             detail: detail(now: context.date), isBusy: isFetching) { fetch() }
        }
        .help("Fetch the project, and count the commits of the branch again")
    }

    /// For example "Last fetched 3 min. ago". Git writes the time of each fetch, also of a fetch in the terminal.
    private func detail(now: Date) -> String {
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
            await reload()
            isFetching = false
        }
    }
}

/// **Fetch**, the card of the main branch and **Push** in **Git**, between the changes that are not committed
/// and the last commit. The card of the main branch shows only when the main branch has new commits:
/// **Overview** always shows it, with **Reset**.
struct GitSyncRow: View {
    @Environment(AppModel.self) private var model
    let target: EditorTarget
    /// Reads the history and the changes again after an action.
    let reload: () async -> Void
    @State private var mainStatus: MainStatus?
    @State private var isSyncing = false

    var body: some View {
        VStack(spacing: 8) {
            // One row from 300 points up, else one under the other. The ideal width makes long lines truncate, not wrap the row.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { buttons }.frame(idealWidth: 300, maxWidth: .infinity)
                VStack(spacing: 8) { buttons }
            }
            PushButton(target: target)
        }
        .task(id: target.path) {
            // The terminal can fetch or change the branch at any time.
            while !Task.isCancelled {
                if !isSyncing { await readStatus() }
                try? await Task.sleep(for: .seconds(5))
            }
        }
    }

    @ViewBuilder private var buttons: some View {
        FetchButton(target: target) { await readAll() }
        if let mainStatus, mainStatus.sync.behind > 0 {
            MainSyncButtons(target: target, status: mainStatus, isCompact: true, isSyncing: $isSyncing) { await readAll() }
        }
    }

    private func readStatus() async {
        mainStatus = await model.gitSync.mainStatus(of: target)
    }

    private func readAll() async {
        await readStatus()
        await reload()
    }
}
