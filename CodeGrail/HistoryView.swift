import AppKit
import SwiftUI
import WorkspaceCore

/// One commit with its branches and tags.
struct CommitRow: View {
    @Environment(\.theme) private var theme
    let commit: Commit

    var subjectLines = 1
    @Environment(\.backgroundProminence) private var prominence

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(commit.subject).font(.body.weight(.medium)).lineLimit(subjectLines)
            if !commit.refs.isEmpty {
                HStack(spacing: 6) {
                    ForEach(Array(commit.refs.enumerated()), id: \.offset) { index, ref in
                        Text(ref).font(.caption.monospaced()).lineLimit(1).truncationMode(.middle)
                            .foregroundStyle(prominence == .increased ? AnyShapeStyle(.primary) : index == 0 ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                            .padding(.horizontal, 8).padding(.vertical, 2)
                            .background((index == 0 ? theme.accent : Color.secondary).opacity(0.12), in: Capsule())
                    }
                }
            }
            Text("\(commit.author) · \(commit.date, format: .relative(presentation: .named, unitsStyle: .abbreviated))")
                .foregroundStyle(.secondary).lineLimit(1)
        }
        .font(.callout)
        .commitMenu(commit)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension View {
    /// Show the short commit ID on hover and copy the full ID from the menu.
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
