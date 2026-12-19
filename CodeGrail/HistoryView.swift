import AppKit
import SwiftUI
import WorkspaceCore

/// One commit with its branches and tags.
struct CommitRow: View {
    let commit: Commit

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                Text(commit.subject).fontWeight(.medium).lineLimit(1)
                ForEach(commit.refs, id: \.self) { ref in
                    Text(ref)
                        .font(.caption)
                        .padding(.horizontal, 6).padding(.vertical, 1)
                        .background(.tint.opacity(0.15), in: Capsule())
                }
            }
            HStack(spacing: 6) {
                Text(commit.author)
                Text(commit.date, format: .relative(presentation: .named))
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
        .commitMenu(commit)
    }
}

extension View {
    /// The commit id is a detail, so it shows only on hover and in the context menu.
    func commitMenu(_ commit: Commit) -> some View {
        help("Commit \(commit.shortHash)")
            .contextMenu {
                Button("Copy Commit ID") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(commit.hash, forType: .string)
                }
            }
    }

    /// Reads the last commits of the branch in `path` while the view shows.
    /// The container can commit at any time, so it reads them again every 5 seconds.
    func readsHistory(of path: String, runner: CommandRunner, into commits: Binding<[Commit]>,
                      message: Binding<String?>) -> some View {
        task(id: path) {
            while !Task.isCancelled {
                do {
                    commits.wrappedValue = try await GitHistory(runner: runner).commits(in: path)
                    message.wrappedValue = nil
                } catch {
                    message.wrappedValue = error.localizedDescription
                }
                try? await Task.sleep(for: .seconds(5))
            }
        }
    }
}
