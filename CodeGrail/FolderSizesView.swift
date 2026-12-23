import SwiftUI
import WorkspaceCore

/// What uses the disk space of a folder: a list of its files and folders, and a map where the area shows the size.
/// A click on a folder shows its content. A sub view of the overview, a project page or **Home**, with **Back** in the toolbar.
/// **Show Subfolders** at the top right shows the content of all folders in the map.
/// On a project page and **Home**, a menu next to it selects the main checkout or a worktree.
struct FolderSizesView: View {
    @Environment(\.theme) private var theme
    @Environment(AppModel.self) private var model
    let path: String
    @AppStorage("showsSubfolderSizes") private var showsSubfolders = false
    @State private var root: FolderSize?
    @State private var isMeasuring = true
    /// The names of the folders from `path` to the folder that shows.
    @State private var shown: [String] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top, spacing: 16) {
                PageIcon(systemImage: "square.grid.3x3.square")
                VStack(alignment: .leading, spacing: 8) {
                    Text("Folder Sizes").font(.largeTitle.weight(.bold))
                    FolderLine(path: ([path] + shown).joined(separator: "/"))
                }
                Spacer(minLength: 16)
                Toggle("Show Subfolders", isOn: $showsSubfolders)
                    .toggleStyle(.switch)
                    .fixedSize()
                    .help("Show the content of all folders in the map, not only the files and folders of the list")
                if projectFolders.count > 1 {
                    Picker("Folder", selection: Binding(get: { path }, set: { model.folderSizesPath = $0 })) {
                        ForEach(projectFolders) { Text($0.name).tag($0.path) }
                    }
                    .fixedSize()
                    .help("Show the main checkout or a worktree of the project")
                }
            }
            if let folder = root?.folder(at: shown) {
                breadcrumbs(bytes: folder.bytes)
                HStack(alignment: .top, spacing: 16) {
                    list(folder).frame(width: 280)
                    GeometryReader { geometry in
                        let size = CGSize(width: geometry.size.width, height: max(0, geometry.size.height - FolderMapView.footerHeight))
                        FolderMapView(tiles: FolderMap.tiles(of: folder, in: size, subfolders: showsSubfolders), showsSubfolders: showsSubfolders, size: size) { open(folder.children[$0]) }
                    }
                }
            } else if isMeasuring {
                ProgressView("Measuring the files…").frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ContentUnavailableView("Cannot Read the Folder", systemImage: "folder.badge.questionmark",
                                       description: Text("The folder is gone, or the app has no access to it."))
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(theme.page)
        .task {
            root = await FolderSize.scan(path: path)
            isMeasuring = false
        }
    }

    /// The folders of the project. Empty on the overview of a folder, which shows only its own sizes.
    private var projectFolders: [EditorTarget] {
        guard model.selectedTarget == nil, let projectPath = model.snapshot?.target(withPath: path)?.projectPath,
              let project = model.snapshot?.projects.first(where: { $0.path == projectPath }) else { return [] }
        return [project.mainCheckout] + project.worktrees
    }

    private func open(_ item: FolderSize) {
        if item.isFolder { shown.append(item.name) }
    }

    private func breadcrumbs(bytes: Int64) -> some View {
        HStack(spacing: 6) {
            ForEach(0...shown.count, id: \.self) { depth in
                if depth > 0 { Image(systemName: "chevron.right").imageScale(.small).foregroundStyle(.tertiary) }
                let name = depth == 0 ? (path as NSString).lastPathComponent : shown[depth - 1]
                if depth == shown.count {
                    Text(name).fontWeight(.semibold)
                } else {
                    Button(name) { shown = Array(shown.prefix(depth)) }
                        .buttonStyle(.link)
                        .help("Show the folder \(name)")
                }
            }
            Text(bytes.formatted(.byteCount(style: .file))).monospacedDigit().foregroundStyle(.secondary)
        }
        .lineLimit(1)
    }

    private func list(_ folder: FolderSize) -> some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(Array(folder.children.enumerated()), id: \.element.name) { index, item in
                    if item.isFolder {
                        Button { open(item) } label: { row(item, index: index) }
                            .buttonStyle(.plain)
                            .help("Show the content of \(item.name)")
                    } else {
                        row(item, index: index)
                    }
                }
            }
            .padding(8)
        }
        .card(padding: 0)
    }

    private func row(_ item: FolderSize, index: Int) -> some View {
        HStack(spacing: 8) {
            Image(systemName: item.isFolder ? "folder.fill" : "doc.fill")
                .foregroundStyle(theme.mapColor(index))
                .frame(width: 18)
            Text(item.name).lineLimit(1).truncationMode(.middle)
            Spacer(minLength: 8)
            Text(item.bytes.formatted(.byteCount(style: .file))).monospacedDigit().foregroundStyle(.secondary)
        }
        .padding(.horizontal, 8).padding(.vertical, 5)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// The map with a line under it for the file at the pointer. VoiceOver reads the list, which has the same content.
private struct FolderMapView: View {
    static let footerHeight: CGFloat = 28
    let tiles: [FolderMap.Tile]
    let showsSubfolders: Bool
    let size: CGSize
    /// Opens the child of the folder with this index.
    let open: (Int) -> Void
    @State private var hovered: FolderMap.Tile?

    var body: some View {
        VStack(spacing: 0) {
            FolderMapCanvas(tiles: tiles, showsSubfolders: showsSubfolders)
                .frame(width: size.width, height: size.height)
                .overlay(alignment: .topLeading) {
                    if let hovered {
                        Rectangle().strokeBorder(.primary, lineWidth: 2)
                            .frame(width: hovered.rect.width, height: hovered.rect.height)
                            .offset(x: hovered.rect.minX, y: hovered.rect.minY)
                            .allowsHitTesting(false)
                    }
                }
                .contentShape(Rectangle())
                .onContinuousHover { phase in
                    if case .active(let point) = phase { hovered = FolderMap.tile(at: point, in: tiles) } else { hovered = nil }
                }
                .onTapGesture { point in
                    if let tile = FolderMap.tile(at: point, in: tiles) { open(tile.group) }
                }
                .onChange(of: tiles) { hovered = nil }
            HStack {
                Text(hovered?.path ?? "Click a folder to show its content.").lineLimit(1).truncationMode(.middle)
                Spacer()
                if let hovered { Text(hovered.bytes.formatted(.byteCount(style: .file))).monospacedDigit() }
            }
            .font(.callout)
            .foregroundStyle(.secondary)
            .frame(height: Self.footerHeight)
        }
        .accessibilityHidden(true)
    }
}

/// Its own view, so a move of the pointer does not draw thousands of tiles again.
private struct FolderMapCanvas: View {
    @Environment(\.theme) private var theme
    let tiles: [FolderMap.Tile]
    let showsSubfolders: Bool

    var body: some View {
        Canvas { context, _ in
            for tile in tiles {
                let color = theme.mapColor(tile.group)
                // The gap between the tiles.
                let rect = tile.rect.insetBy(dx: 0.5, dy: 0.5)
                // A folder with its content in it is lighter than the content.
                if tile.isFolder && tile.hasLabel && showsSubfolders {
                    context.fill(Path(rect), with: .color(color.opacity(0.2)))
                } else {
                    context.fill(Path(rect), with: .linearGradient(Gradient(colors: [color.opacity(0.45), color.opacity(0.8)]),
                                                                  startPoint: rect.origin, endPoint: CGPoint(x: rect.maxX, y: rect.maxY)))
                }
                if tile.hasLabel {
                    let label = Text(verbatim: tile.name + "  " + tile.bytes.formatted(.byteCount(style: .file)))
                    context.draw(label.font(.caption.weight(tile.isFolder ? .semibold : .regular)), in: CGRect(
                        x: rect.minX + 4, y: rect.minY + 2, width: rect.width - 8, height: FolderMap.labelHeight - 4))
                }
            }
        }
        .background(Color(nsColor: .controlBackgroundColor))
    }
}
