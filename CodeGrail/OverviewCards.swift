import AppKit
import SwiftUI
import WorkspaceCore

extension View {
    /// A card: a light area with round corners and a thin border. In a grid row, it fills the height of the row.
    func card(padding: CGFloat = 20) -> some View {
        self.padding(padding)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(.separator.opacity(0.6)))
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
    @Environment(\.theme) private var theme
    @ViewBuilder let content: Content

    var body: some View {
        ScrollView {
            VStack(spacing: 20) { content }
                .padding(24)
                .frame(maxWidth: 1200)
                .frame(maxWidth: .infinity)
        }
        .background(theme.page)
    }
}

/// The title row of a card: an icon, the title, a count if it is not 0, and a control at the right.
struct CardHeader<Trailing: View>: View {
    let title: String
    let systemImage: String
    var count = 0
    @ViewBuilder let trailing: Trailing

    init(_ title: String, systemImage: String, count: Int = 0, @ViewBuilder trailing: () -> Trailing) {
        self.title = title
        self.systemImage = systemImage
        self.count = count
        self.trailing = trailing()
    }

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: systemImage).foregroundStyle(.secondary)
            Text(title).font(.title3.weight(.semibold))
            if count > 0 {
                Text("\(count)").font(.callout.weight(.medium)).foregroundStyle(.tint)
                    .padding(.horizontal, 8).padding(.vertical, 2)
                    .background(.tint.opacity(0.12), in: Capsule())
            }
            Spacer()
            trailing
        }
    }
}

/// A link button with a chevron, for example "Show All >".
struct ShowAllButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) { Text("Show All"); Image(systemName: "chevron.right").imageScale(.small) }
        }
        .buttonStyle(.link)
    }
}

/// The large icon at the start of a page header: a white symbol on a blue tile.
struct PageIcon: View {
    @Environment(\.theme) private var theme
    let systemImage: String

    var body: some View {
        Image(systemName: systemImage)
            .font(.system(size: 26, weight: .medium))
            .foregroundStyle(.white)
            .frame(width: 56, height: 56)
            .background(theme.accent.gradient, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

/// A folder path with a button that shows the folder in the Finder.
struct FolderLine: View {
    let path: String

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "folder")
            Text(path).lineLimit(1).truncationMode(.middle).textSelection(.enabled).help(path)
            Button("Show in Finder", systemImage: "arrow.up.forward.square") {
                NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
            .help("Show the folder in the Finder")
        }
        .foregroundStyle(.secondary)
    }
}

/// A link to the page of the repository in the browser, on any git host.
struct RemoteLine: View {
    let remote: ProjectRemote

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "globe").foregroundStyle(.secondary)
            Link(remote.url.absoluteString.replacing("https://", with: ""), destination: remote.url)
                .lineLimit(1)
                .truncationMode(.middle)
                .help("Open the repository in the browser")
        }
    }
}

/// A small symbol in a tinted square, at the start of a row in a card.
struct IconBadge: View {
    let systemImage: String
    let color: Color

    var body: some View {
        Image(systemName: systemImage)
            .foregroundStyle(color)
            .frame(width: 30, height: 30)
            .background(color.opacity(0.1), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

/// The last 5 commits of a branch on a time line.
struct HistoryCard: View {
    @Environment(\.theme) private var theme
    let branch: String?
    let commits: [Commit]
    let message: String?
    /// Opens all commits in another view. Without it, the card shows more commits in place.
    var open: ((Commit.ID) -> Void)?
    var showAll: (() -> Void)?
    @State private var showsMore = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            CardHeader("Git history", systemImage: "clock.arrow.circlepath") {
                if let showAll {
                    ShowAllButton(action: showAll)
                } else if commits.count > OverviewContent.shownCommits {
                    Button(showsMore ? "Show Less" : "Show More") { showsMore.toggle() }.buttonStyle(.link)
                }
            }
            if let message {
                Text(message).foregroundStyle(.secondary)
            }
            VStack(alignment: .leading, spacing: 16) {
                ForEach(Array((showsMore ? commits : Array(commits.prefix(OverviewContent.shownCommits))).enumerated()), id: \.element.id) { index, commit in
                    HStack(alignment: .top, spacing: 14) {
                        Circle()
                            .strokeBorder(index == 0 ? theme.accent : Color.secondary, lineWidth: 2)
                            .background(Circle().fill(Color(nsColor: .controlBackgroundColor)))
                            .frame(width: 12, height: 12)
                            .padding(.top, 3)
                        if let open {
                            Button { open(commit.id) } label: { CommitRow(commit: commit) }
                                .buttonStyle(.plain)
                        } else {
                            CommitRow(commit: commit)
                        }
                    }
                }
            }
            // The line of the time line runs through the centers of the circles.
            .background(alignment: .leading) {
                Rectangle().fill(.separator).frame(width: 1.5).padding(.leading, 5.25).padding(.vertical, 8)
            }
        }
        .card()
    }
}
