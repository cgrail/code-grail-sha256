import SwiftUI
import WorkspaceCore

/// The row of a clone in the sidebar, in the place of the new project.
struct CloneRow: View {
    @Environment(\.theme) private var theme
    let clone: ProjectClone

    var body: some View {
        HStack {
            Image(systemName: "book.closed").foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 1) {
                Text(clone.repository.name).font(.headline).lineLimit(1)
                Text(clone.status).font(.caption).monospacedDigit().foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
            if case .failed = clone.state {
                Circle().fill(theme.danger).frame(width: 7, height: 7).help("The clone failed")
            } else {
                ProgressView().controlSize(.mini).help("The clone runs")
            }
        }
        .padding(.top, 8)
    }
}

/// The page of a clone: the last line of git, which holds the percent, the time since the start and the log.
struct ClonePage: View {
    @Environment(\.theme) private var theme
    @Environment(AppModel.self) private var model
    let clone: ProjectClone
    @AppStorage("showsStartLog") private var showsLog = false
    @State private var showsGitLFSInstall = false

    var body: some View {
        CardPage {
            HStack(alignment: .top, spacing: 16) {
                PageIcon(systemImage: "arrow.down.circle")
                VStack(alignment: .leading, spacing: 4) {
                    Text(clone.repository.name).font(.largeTitle.weight(.bold))
                    Text(clone.path).foregroundStyle(.secondary).textSelection(.enabled)
                }
            }
            .padding(.horizontal, 4)
            .padding(.bottom, 8)
            VStack(alignment: .leading, spacing: 12) {
                if case .failed(let message, let missesGitLFS) = clone.state {
                    failure(message, missesGitLFS: missesGitLFS)
                } else {
                    progress
                }
                LogControls(log: clone.log.text, showsLog: $showsLog)
                if showsLog { LogTerminal(path: clone.logPath) }
            }
            .card()
        }
    }

    private var progress: some View {
        Group {
            CardHeader("Cloning the Repository", systemImage: "arrow.down.circle") {
                TimelineView(.periodic(from: clone.startedAt, by: 1)) { context in
                    Text(StartLog.elapsedText(seconds: context.date.timeIntervalSince(clone.startedAt)))
                        .monospacedDigit().foregroundStyle(.secondary)
                }
            }
            HStack {
                ProgressView().controlSize(.small)
                Text(clone.log.lastLine.isEmpty ? "Starting the clone…" : clone.log.lastLine)
                    .monospacedDigit().lineLimit(1).truncationMode(.middle)
            }
        }
    }

    @ViewBuilder
    private func failure(_ message: String, missesGitLFS: Bool) -> some View {
        CardHeader("The clone failed", systemImage: "exclamationmark.triangle") { EmptyView() }
        Text(message).foregroundStyle(theme.danger).textSelection(.enabled)
        if showsGitLFSInstall {
            CommandTerminalBox(title: "Install Git LFS",
                               message: "The terminal runs \"brew install git-lfs\" on your Mac, then checks out the files in \(clone.path).",
                               command: TerminalCommand.installGitLFS(checkingOut: clone.path)) {
                Task { await model.finishClone(clone) }
            }
        } else {
            HStack {
                // The folder of a clone without its large files is there, so a new clone would fail.
                if missesGitLFS {
                    Button("Install Git LFS…") { showsGitLFSInstall = true }
                } else {
                    Button("Try Again") { model.cloneProject(clone.repository, options: clone.options) }
                }
                Button("Remove from Sidebar") { model.removeClone(clone) }
            }
        }
    }
}
