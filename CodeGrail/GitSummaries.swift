import SwiftUI
import WorkspaceCore

/// "1 file" or "13 files".
func fileCount(_ count: Int) -> String {
    count == 1 ? "1 file" : "\(count) files"
}

/// The lines that the changes add in green and remove in red, like "+120 −40".
struct LineCountsText: View {
    @Environment(\.theme) private var theme
    let counts: LineCounts
    /// White on the selection color, where green and red are hard to read.
    var onSelection = false

    var body: some View {
        HStack(spacing: 5) {
            Text("+\(counts.added)").foregroundStyle(onSelection ? theme.onSelection : theme.added)
            Text("−\(counts.removed)").foregroundStyle(onSelection ? theme.onSelection : theme.removed)
        }
        .monospacedDigit()
        .help("Added and removed lines. Lines of new files do not count.")
    }
}

/// The header of the changes, next to the form of the next commit.
struct GitChangesSummary: View {
    let count: Int
    let lines: LineCounts?

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text("Uncommitted changes").font(.title3.bold())
            HStack(spacing: 8) {
                Text(fileCount(count)).foregroundStyle(.secondary)
                if let lines { LineCountsText(counts: lines) }
            }
            .font(.callout)
        }
        .padding(.horizontal, 18)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

/// The subject, the body and the facts of the selected commit, above its changed files.
struct GitCommitSummary: View {
    let commit: Commit
    @State private var showsMessage = false
    /// The body shows 3 lines. The rest scrolls.
    private static let bodyHeight = 3 * NSLayoutManager().defaultLineHeight(for: .preferredFont(forTextStyle: .callout))

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(commit.subject).font(.title3.bold()).lineLimit(1).help(commit.subject)
            if !commit.body.isEmpty { messageBody }
            HStack(spacing: 12) {
                GitAuthor(commit: commit)
                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(commit.hash, forType: .string)
                } label: {
                    HStack(spacing: 6) {
                        Text(commit.shortHash).monospaced()
                        Image(systemName: "doc.on.doc")
                    }
                }
                .buttonStyle(.plain)
                .fixedSize()
                .help("Copy Commit ID")
                .accessibilityLabel("Copy Commit ID \(commit.shortHash)")
                if !commit.refs.isEmpty {
                    ViewThatFits(in: .horizontal) {
                        Label(commit.refs.joined(separator: "  ·  "), systemImage: "arrow.triangle.branch")
                            .foregroundStyle(.tint).lineLimit(1)
                        Color.clear.frame(width: 0, height: 0)
                    }
                    .layoutPriority(-1)
                }
            }
            .font(.callout)
            .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, minHeight: 76, alignment: .leading)
        .sheet(isPresented: $showsMessage) { GitMessageSheet(commit: commit) }
    }

    private var messageBody: some View {
        let text = Text(commit.body).font(.callout).textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
        // The first view that fits in 3 lines: the whole body, or else a scroll view and a button for the whole message.
        return ViewThatFits(in: .vertical) {
            text.fixedSize(horizontal: false, vertical: true)
            HStack(alignment: .top, spacing: 8) {
                ScrollView { text }
                Button { showsMessage = true } label: { Image(systemName: "arrow.up.left.and.arrow.down.right") }
                    .buttonStyle(.borderless)
                    .help("Show the whole message")
                    .accessibilityLabel("Show the whole message")
            }
        }
        .frame(maxHeight: Self.bodyHeight)
    }
}

/// The whole message of a commit, in a sheet.
private struct GitMessageSheet: View {
    @Environment(\.dismiss) private var dismiss
    let commit: Commit

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text(commit.subject).font(.title3.bold())
                    Text(commit.body)
                }
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(20)
            }
            HStack {
                Text(commit.shortHash).monospaced().foregroundStyle(.secondary)
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
            }
            .padding([.horizontal, .bottom], 20)
        }
        .frame(minWidth: 520, idealWidth: 640, minHeight: 360, idealHeight: 520)
    }
}
