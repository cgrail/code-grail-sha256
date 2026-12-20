import AppKit
import SwiftUI
import WorkspaceCore

/// The diff of one file, in one column or side by side.
struct DiffView: View {
    let title: String
    /// `nil` while the diff loads.
    let lines: [DiffLine]?
    let message: String?
    /// While set, the arrow keys scroll the diff, and Esc calls it to give the keys back to the list.
    var leave: (() -> Void)?
    @AppStorage("splitsDiff") private var splits = false
    @AppStorage("wrapsDiff") private var wraps = true
    /// The view that reads the diff also reads this setting, because git leaves out the whitespace changes.
    static let whitespaceKey = "showsWhitespaceChanges"
    @AppStorage(DiffView.whitespaceKey) private var showsWhitespace = true
    @State private var sync = ScrollSync()
    /// The width of one character of the diff font.
    private static let characterWidth = ("M" as NSString).size(withAttributes: [.font: NSFont.monospacedSystemFont(
        ofSize: NSFont.preferredFont(forTextStyle: .callout).pointSize, weight: .regular)]).width

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Image(systemName: "doc.text").foregroundStyle(.secondary)
                Text(title).font(.body.weight(.semibold)).lineLimit(1).truncationMode(.head).help(title)
                Spacer()
                Picker("Diff", selection: $splits) {
                    Text("Unified").tag(false)
                    Text("Split").tag(true)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
                .help("Show the old and new lines in one column, or side by side")
                Menu {
                    Toggle("Wrap Lines", isOn: $wraps)
                    Toggle("Show Whitespace Changes", isOn: $showsWhitespace)
                } label: {
                    Image(systemName: "gearshape")
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .help("Options of the diff")
            }
            .gitPaneHeader()
            Divider()
            content
        }
        .onArrowKeys { key in
            guard let leave else { return false }
            let step: CGFloat = 40
            switch key {
            case .up: return sync.scroll(by: CGSize(width: 0, height: -step))
            case .down: return sync.scroll(by: CGSize(width: 0, height: step))
            case .left: return sync.scroll(by: CGSize(width: -step, height: 0))
            case .right: return sync.scroll(by: CGSize(width: step, height: 0))
            case .escape:
                leave()
                return true
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        if let message {
            ContentUnavailableView("No Diff", systemImage: "doc.text", description: Text(message))
        } else if let lines, lines.isEmpty {
            ContentUnavailableView("No Text Changes", systemImage: "doc", description: Text(showsWhitespace
                ? "The file is binary, empty, or only its mode changed."
                : "The file is binary, empty, or only its mode or whitespace changed."))
        } else if let lines {
            GeometryReader { proxy in
                if wraps {
                    ScrollView { styled(rows(lines, width: nil)).background(VisibleScrollBars(sync: sync)) }
                } else if splits {
                    let rows = GitDiff.splitRows(lines)
                    let width = textWidth(lines, viewWidth: proxy.size.width)
                    HStack(spacing: 0) {
                        column(rows, \.left, number: \.oldNumber, width: width)
                            .scrollIndicators(.hidden, axes: .vertical)
                        Divider()
                        column(rows, \.right, number: \.newNumber, width: width)
                    }
                } else {
                    ScrollView([.vertical, .horizontal]) {
                        styled(rows(lines, width: textWidth(lines, viewWidth: proxy.size.width)))
                            .background(VisibleScrollBars(sync: sync))
                    }
                }
            }
        } else if !title.isEmpty {
            ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            Color.clear
        }
    }
}

extension DiffView {
    private func styled(_ rows: some View) -> some View {
        rows.font(.system(.callout, design: .monospaced)).textSelection(.enabled)
    }

    /// One side of the split diff when lines do not wrap. It has its own scroll bars, and scrolls with the other side.
    private func column(_ rows: [SplitRow], _ side: KeyPath<SplitRow, DiffLine?>, number: KeyPath<DiffLine, Int?>,
                        width: CGFloat) -> some View {
        ScrollView([.vertical, .horizontal]) {
            styled(LazyVStack(alignment: .leading, spacing: 0) {
                ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                    let line = row[keyPath: side]
                    DiffLineRow(line: line, numbers: [line?[keyPath: number]], textWidth: width)
                }
            })
            .background(VisibleScrollBars(sync: sync))
        }
    }

    /// The rows of the unified diff, or of the split diff when lines wrap.
    /// `textWidth` is the width of the text when lines do not wrap, else `nil`.
    private func rows(_ lines: [DiffLine], width textWidth: CGFloat?) -> some View {
        LazyVStack(alignment: .leading, spacing: 0) {
            if splits {
                ForEach(Array(GitDiff.splitRows(lines).enumerated()), id: \.offset) { _, row in
                    if let hunk = row.left, hunk.kind == .hunk {
                        DiffLineRow(line: hunk, numbers: [nil], textWidth: textWidth)
                    } else {
                        HStack(alignment: .top, spacing: 0) {
                            DiffLineRow(line: row.left, numbers: [row.left?.oldNumber], textWidth: textWidth)
                            Divider()
                            DiffLineRow(line: row.right, numbers: [row.right?.newNumber], textWidth: textWidth)
                        }
                        .fixedSize(horizontal: false, vertical: true)
                    }
                }
            } else {
                ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                    DiffLineRow(line: line, numbers: [line.oldNumber, line.newNumber], textWidth: textWidth)
                }
            }
        }
    }

    /// The longest line, or the free space of a column if it is wider. All rows then have the same width.
    // shortcut: counts a tab as 8 characters and each character as one font width. Measure the text if wide characters look cut.
    private func textWidth(_ lines: [DiffLine], viewWidth: CGFloat) -> CGFloat {
        let longest = lines.lazy.filter { $0.kind != .hunk }
            .map { $0.text.count + $0.text.filter { $0 == "\t" }.count * 7 }.max() ?? 0
        let columns: CGFloat = splits ? 2 : 1
        let scrollBar = NSScroller.scrollerWidth(for: .regular, scrollerStyle: .legacy)
        let free = (viewWidth - scrollBar - (splits ? 1 : 0)) / columns - DiffLineRow.gutter(splits ? 1 : 2)
        return max(CGFloat(longest) * Self.characterWidth + 8, free)
    }
}

/// One line of a diff with its line numbers. An empty `line` fills the space next to a lone change in the split diff.
private struct DiffLineRow: View {
    @Environment(\.theme) private var theme
    let line: DiffLine?
    let numbers: [Int?]
    /// The width of the text when lines do not wrap, else `nil`.
    let textWidth: CGFloat?

    /// The width of the line numbers and the marker in front of the text.
    static func gutter(_ numbers: Int) -> CGFloat { CGFloat(numbers) * 50 + 14 }

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            ForEach(Array(numbers.enumerated()), id: \.offset) { _, number in
                Text(number.map(String.init) ?? "")
                    .frame(width: 44, alignment: .trailing)
                    .padding(.trailing, 6)
                    .foregroundStyle(.secondary)
            }
            Text(marker).frame(width: 14)
            // A space keeps the height of an empty line, so that the columns of the split diff stay level.
            Text(line.map { $0.text.isEmpty ? " " : $0.text } ?? " ")
                .foregroundStyle(line?.kind == .hunk ? .secondary : .primary)
                .fixedSize(horizontal: textWidth != nil, vertical: false)
                .frame(width: textWidth, alignment: .leading)
                .frame(maxWidth: textWidth == nil ? .infinity : nil, alignment: .leading)
        }
        .padding(.vertical, 2)
        .frame(maxHeight: textWidth == nil ? .infinity : nil, alignment: .top)
        .background(alignment: .leading) {
            if line?.kind == .added || line?.kind == .removed {
                Rectangle().fill(background).frame(width: Self.gutter(numbers.count) - 14)
            }
        }
        .background { Rectangle().fill(background) }
    }

    private var marker: String {
        switch line?.kind {
        case .added: return "+"
        case .removed: return "−"
        default: return ""
        }
    }

    private var background: Color {
        switch line?.kind {
        case .added: return theme.added.opacity(0.13)
        case .removed: return theme.removed.opacity(0.12)
        case .hunk: return theme.accent.opacity(0.08)
        case nil: return .secondary.opacity(0.06)
        case .context: return .clear
        }
    }
}
