import CoreGraphics

/// The map of a folder: each file and folder is a rectangle, and its area shows its space on disk.
/// The rectangles of a folder are inside the rectangle of the folder.
public enum FolderMap {
    public struct Tile: Equatable, Sendable {
        public let rect: CGRect
        /// The path below the folder of the map.
        public let path: String
        public let name: String
        public let bytes: Int64
        public let isFolder: Bool
        /// The index of the child of the folder of the map that holds this tile.
        public let group: Int
        /// `true` when the tile has space for its name. A folder has it in a bar at its top.
        public let hasLabel: Bool
    }

    public static let labelHeight: CGFloat = 18
    /// Smaller tiles are not visible, and a large folder has too many of them to draw.
    static let smallestArea = 16.0

    /// The tiles of everything in `folder`, or without `subfolders` only of its direct files and folders. A folder comes before its content.
    public static func tiles(of folder: FolderSize, in size: CGSize, subfolders: Bool = true) -> [Tile] {
        var tiles: [Tile] = []
        add(folder.children, in: CGRect(origin: .zero, size: size), parent: "", group: nil, subfolders: subfolders, to: &tiles)
        return tiles
    }

    /// The smallest tile at `point`.
    public static func tile(at point: CGPoint, in tiles: [Tile]) -> Tile? {
        tiles.last { $0.rect.contains(point) }
    }

    private static func add(_ items: [FolderSize], in area: CGRect, parent: String, group: Int?, subfolders: Bool, to tiles: inout [Tile]) {
        for (index, rect) in rects(for: items.map { Double($0.bytes) }, in: area).enumerated() {
            let item = items[index]
            let path = parent + item.name
            let hasLabel = rect.width >= 60 && rect.height >= (item.isFolder ? 40 : labelHeight)
            tiles.append(Tile(rect: rect, path: path, name: item.name, bytes: item.bytes, isFolder: item.isFolder,
                              group: group ?? index, hasLabel: hasLabel))
            guard item.isFolder, subfolders else { continue }
            var content = rect
            if hasLabel {
                content = rect.insetBy(dx: 2, dy: 2)
                content.origin.y += labelHeight - 2
                content.size.height -= labelHeight - 2
            }
            add(item.children, in: content, parent: path + "/", group: group ?? index, subfolders: true, to: &tiles)
        }
    }

    /// Splits `area` into one rectangle for each size, as square as possible ("squarified treemap").
    /// `sizes` has the largest first. The sizes at the end that are too small to see get no rectangle.
    static func rects(for sizes: [Double], in area: CGRect) -> [CGRect] {
        let total = sizes.reduce(0, +)
        guard total > 0, area.width > 0, area.height > 0 else { return [] }
        let scale = Double(area.width * area.height) / total
        let areas = sizes.map { $0 * scale }.prefix { $0 >= smallestArea }
        var rects: [CGRect] = []
        var rest = area
        var start = 0
        while start < areas.count {
            let isWide = rest.width >= rest.height
            let side = Double(isWide ? rest.height : rest.width)
            // How far the worst rectangle of a row is from a square.
            func worst(_ sum: Double, smallest: Double) -> Double {
                max(side * side * areas[start] / (sum * sum), sum * sum / (side * side * smallest))
            }
            var end = start + 1
            var sum = areas[start]
            while end < areas.count, worst(sum + areas[end], smallest: areas[end]) <= worst(sum, smallest: areas[end - 1]) {
                sum += areas[end]
                end += 1
            }
            let depth = sum / side
            var offset = 0.0
            for index in start..<end {
                let length = areas[index] / depth
                rects.append(isWide ? CGRect(x: rest.minX, y: rest.minY + offset, width: depth, height: length)
                                    : CGRect(x: rest.minX + offset, y: rest.minY, width: length, height: depth))
                offset += length
            }
            if isWide {
                rest = CGRect(x: rest.minX + depth, y: rest.minY, width: rest.width - depth, height: rest.height)
            } else {
                rest = CGRect(x: rest.minX, y: rest.minY + depth, width: rest.width, height: rest.height - depth)
            }
            start = end
        }
        return rects
    }
}
