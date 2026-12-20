import SwiftUI
import WorkspaceCore

struct GitAuthor: View {
    let commit: Commit

    var body: some View {
        let date = Text(commit.date, format: .relative(presentation: .named, unitsStyle: .abbreviated))
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 5) {
                Text(commit.author)
                Text("·")
                date
            }
            date
        }
        .lineLimit(1)
        .help(commit.author)
    }
}

struct GitCommitRow: View {
    @Environment(\.theme) private var theme
    let commit: Commit
    let selected: Bool
    /// `true` while **History** has the keyboard focus.
    var active = true

    private var emphasized: Bool { selected && active }

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            TimelineDot(color: emphasized ? theme.onSelection : selected ? theme.selection : .secondary.opacity(0.6), filled: selected)
                .padding(.top, 3)
            content
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.vertical, 9)
        .padding(.horizontal, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .timelineRail(color: .secondary.opacity(0.3))
        .gitSelected(selected, active: active, inset: 3)
        .contentShape(Rectangle())
        .commitMenu(commit)
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(commit.subject).font(.body.weight(.semibold)).lineLimit(2)
            HStack(spacing: 8) {
                GitAuthor(commit: commit)
                    .font(.callout)
                    .fixedSize(horizontal: false, vertical: true)
                    .foregroundStyle(.secondary)
                if let ref = commit.refs.first {
                    Text(ref).lineLimit(1).truncationMode(.middle)
                        .font(.caption.monospaced().weight(.medium))
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .foregroundStyle(emphasized ? theme.onSelection : theme.accent)
                        .background((emphasized ? theme.onSelection : theme.accent).opacity(0.16), in: Capsule())
                        .frame(maxWidth: 105, alignment: .leading).fixedSize(horizontal: true, vertical: false)
                        .help(commit.refs.joined(separator: ", "))
                }
            }
        }
    }
}

/// A point on the timeline of **History**. The next commit has a dashed dot, because it does not exist yet.
struct TimelineDot: View {
    let color: Color
    var filled = false
    var dashed = false

    var body: some View {
        Group {
            if filled {
                Circle().fill(color)
            } else {
                // The fill hides the line of the timeline behind the ring.
                Circle().fill(Color(nsColor: .textBackgroundColor))
                    .overlay(Circle().strokeBorder(color, style: StrokeStyle(lineWidth: 1.5, dash: dashed ? [2.5, 2] : [])))
            }
        }
        .frame(width: 10, height: 10)
        .accessibilityHidden(true)
    }
}

private struct TimelineLine: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: rect.midX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        }
    }
}

extension View {
    /// Draws the line of the timeline through the dots of a row with a leading padding of 14, from `top` down.
    func timelineRail(color: Color, dashed: Bool = false, top: CGFloat = 0) -> some View {
        background(alignment: .leading) {
            TimelineLine()
                .stroke(color, style: StrokeStyle(lineWidth: 2, dash: dashed ? [3, 3] : []))
                .frame(width: 10)
                .padding(.top, top)
                .padding(.leading, 14)
                .accessibilityHidden(true)
        }
    }
}

/// The folder distinguishes files with the same name.
struct ChangedFileRow: View {
    @Environment(\.theme) private var theme
    @Environment(\.backgroundProminence) private var prominence
    let file: ChangedFile
    var inGit = false

    var body: some View {
        HStack(spacing: 7) {
            if !inGit { Image(systemName: "doc").foregroundStyle(.secondary).imageScale(.small) }
            Group {
                if inGit { oneLine } else { twoLines }
            }
            .lineLimit(1)
            .help(file.oldPath.map { "Renamed from " + $0 } ?? file.path)
            Spacer(minLength: 0)
            if inGit {
                Image(systemName: status.icon)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(prominence == .increased ? theme.onSelection : status.tint)
                    .accessibilityLabel(file.statusName).help(file.statusName)
            } else {
                let tint = prominence == .increased ? Color.white : color(file)
                Text(file.statusName)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(tint)
                    .padding(.horizontal, 8).padding(.vertical, 3)
                    .background(tint.opacity(0.12), in: Capsule())
                    .fixedSize()
            }
        }
    }

    private var name: String { (file.path as NSString).lastPathComponent }
    private var folder: String { (file.path as NSString).deletingLastPathComponent }

    private var twoLines: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(name).fontWeight(.medium).truncationMode(.middle)
            Text(folder.isEmpty ? "Project folder" : folder)
                .font(.callout).foregroundStyle(.secondary).truncationMode(.head)
        }
    }

    /// "…Core/Sources/WorkingChanges.swift": the name gets the room first, and the folder shows its end.
    private var oneLine: some View {
        HStack(spacing: 0) {
            if !folder.isEmpty {
                Text(folder).foregroundStyle(.secondary).truncationMode(.head)
                Text("/").foregroundStyle(.secondary).layoutPriority(1)
            }
            Text(name).truncationMode(.middle).layoutPriority(1)
        }
    }

    private var status: (icon: String, tint: Color) {
        switch file.status {
        case "A": ("plus.square", theme.added)
        case "?": ("questionmark.square", theme.added)
        case "D": ("minus.square", theme.removed)
        case "U": ("exclamationmark.square", theme.danger)
        case "C": ("plus.square.on.square", theme.added)
        case "R": ("arrow.right.square", theme.renamed)
        default: ("dot.square", theme.modified)
        }
    }

    private func color(_ file: ChangedFile) -> Color {
        switch file.status {
        case "A", "?": theme.added
        case "D", "U": theme.removed
        default: theme.renamed
        }
    }
}
