import Foundation

/// A file or folder with its space on disk. The children of a folder are in the order of their size, the largest first.
public struct FolderSize: Equatable, Sendable {
    public let name: String
    public internal(set) var bytes: Int64
    public let isFolder: Bool
    public internal(set) var children: [FolderSize] = []

    /// The folder at `path` below this folder, by the names of the folders. An empty path gives this folder.
    public func folder(at path: [String]) -> FolderSize? {
        var folder = self
        for name in path {
            guard let child = folder.children.first(where: { $0.isFolder && $0.name == name }) else { return nil }
            folder = child
        }
        return folder
    }

    /// Measures all files below `path`, like `du`: links are not followed, and a file with more hard links counts once.
    /// Gives `nil` when the folder does not exist or the task is cancelled. A folder that the app cannot read has no children.
    public static func scan(path: String) async -> FolderSize? {
        var roots = [strdup(path), nil]
        defer { free(roots[0]) }
        // Without FTS_NOCHDIR, the scan changes the current folder of the whole app.
        guard let tree = fts_open(&roots, FTS_PHYSICAL | FTS_NOCHDIR, nil) else { return nil }
        defer { fts_close(tree) }
        var open: [FolderSize] = []
        var linkedFiles: Set<UInt64> = []
        while let entry = fts_read(tree)?.pointee {
            if Task.isCancelled { return nil }
            switch Int32(entry.fts_info) {
            case FTS_D:
                let name = open.isEmpty ? (path as NSString).lastPathComponent : Self.name(of: entry)
                open.append(FolderSize(name: name, bytes: diskBytes(of: entry), isFolder: true))
            case FTS_DP, FTS_DNR:
                guard var folder = open.popLast() else { return nil }
                folder.children.sort { ($1.bytes, $0.name) < ($0.bytes, $1.name) }
                if open.isEmpty { return folder }
                open[open.count - 1].add(folder)
            case FTS_NS, FTS_ERR, FTS_DC:
                continue
            default:
                guard !open.isEmpty else { return nil }
                if let info = entry.fts_statp?.pointee, info.st_nlink > 1, !linkedFiles.insert(info.st_ino).inserted { continue }
                open[open.count - 1].add(FolderSize(name: name(of: entry), bytes: diskBytes(of: entry), isFolder: false))
            }
        }
        return nil
    }

    private mutating func add(_ child: FolderSize) {
        children.append(child)
        bytes += child.bytes
    }

    private static func diskBytes(of entry: FTSENT) -> Int64 {
        (entry.fts_statp?.pointee.st_blocks ?? 0) * 512
    }

    /// The name is the end of the path. Swift cannot read `fts_name`, a C array without a length.
    private static func name(of entry: FTSENT) -> String {
        String(cString: entry.fts_path + Int(entry.fts_pathlen) - Int(entry.fts_namelen))
    }
}
