import AppKit
import SwiftUI
import WorkspaceCore

extension View {
    /// A card of the overview: a light area with round corners and a thin border.
    func card(padding: CGFloat = 20) -> some View {
        self.padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(.separator))
    }

    /// A tile in a card, for one value. `tint` colors its fill and border.
    func tile(_ tint: Color = .secondary) -> some View {
        padding(16)
            .frame(maxWidth: .infinity, minHeight: 100, alignment: .topLeading)
            .background(tint.opacity(0.06), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(tint.opacity(0.2)))
    }

    /// A small label with a colored fill, for example for a branch name.
    func chip(_ tint: Color = .secondary) -> some View {
        font(.callout.monospaced())
            .padding(.horizontal, 8).padding(.vertical, 3)
            .background(tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
    }
}

/// A page of cards that scrolls, on a gray background.
struct CardPage<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        ScrollView {
            VStack(spacing: 20) { content }
                .padding(24)
                .frame(maxWidth: 1200)
                .frame(maxWidth: .infinity)
        }
        .background(Color(nsColor: .underPageBackgroundColor))
    }
}

/// A small button that copies `text` to the clipboard.
struct CopyButton: View {
    let text: String

    var body: some View {
        Button("Copy", systemImage: "doc.on.doc") {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(text, forType: .string)
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.borderless)
        .help("Copy \(text)")
    }
}

/// The last 3 commits of a branch on a time line.
struct HistoryCard: View {
    let branch: String?
    let commits: [Commit]
    let message: String?
    /// Opens all commits in another view. Without it, the card shows more commits in place.
    var showAll: (() -> Void)?
    @State private var showsMore = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("History of " + (branch ?? "HEAD")).font(.title3.weight(.semibold))
                Spacer()
                if let showAll {
                    Button("Show All", action: showAll).buttonStyle(.borderless)
                } else if commits.count > 3 {
                    Button(showsMore ? "Show Less" : "Show More") { showsMore.toggle() }.buttonStyle(.borderless)
                }
            }
            if let message {
                Text(message).foregroundStyle(.secondary)
            }
            VStack(alignment: .leading, spacing: 14) {
                ForEach(Array((showsMore ? commits : Array(commits.prefix(3))).enumerated()), id: \.element.id) { index, commit in
                    HStack(alignment: .top, spacing: 12) {
                        Circle()
                            .fill(index == 0 ? Color.accentColor : Color.secondary.opacity(0.4))
                            .frame(width: 9, height: 9)
                            .padding(.top, 5)
                        CommitRow(commit: commit)
                    }
                }
            }
            // The line of the time line runs through the centers of the dots.
            .background(alignment: .leading) {
                Rectangle().fill(.separator).frame(width: 1).padding(.leading, 4).padding(.vertical, 6)
            }
        }
        .card()
    }
}

/// The last 3 network connections of a container, all or only the allowed or blocked ones.
struct NetworkCard: View {
    let connections: [NetworkConnection]
    let showAll: () -> Void
    /// `nil` shows all connections, `true` only the allowed ones, `false` only the blocked ones.
    @State private var allowed: Bool?

    var body: some View {
        let shown = connections.filter { allowed == nil || $0.isAllowed == allowed }
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Network").font(.title3.weight(.semibold))
                Spacer()
                Picker("Show", selection: $allowed) {
                    Text("All").tag(Bool?.none)
                    Text("Allowed").tag(Bool?.some(true))
                    Text("Blocked").tag(Bool?.some(false))
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
            }
            if shown.isEmpty {
                Text(connections.isEmpty ? "No connections yet." : "No connections of this kind.").foregroundStyle(.secondary)
            }
            ForEach(Array(shown.prefix(3).enumerated()), id: \.element.id) { index, connection in
                if index > 0 { Divider() }
                row(connection)
            }
            HStack {
                Spacer()
                Button("Show All", action: showAll).buttonStyle(.borderless)
            }
        }
        .card()
    }

    private func row(_ connection: NetworkConnection) -> some View {
        let color: Color = connection.isAllowed ? .green : .red
        return HStack(spacing: 12) {
            Image(systemName: connection.isAllowed ? "checkmark.shield" : "xmark.shield")
                .foregroundStyle(color)
                .frame(width: 30, height: 30)
                .background(color.opacity(0.1), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(connection.host ?? connection.address).font(.body.monospaced()).lineLimit(1).help(connection.address)
                Text(connection.isAllowed ? "Allowed" : "Blocked").font(.caption).foregroundStyle(color)
            }
            Spacer()
            if let lastSeen = connection.lastSeen {
                Text(lastSeen, format: .relative(presentation: .named)).font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}
