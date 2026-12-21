import Foundation

/// A group: folders of different projects that open together in one container or VM, one VS Code window and one terminal,
/// for example to let Claude Code search all of them. The folder of the group has a link to each folder.
/// Git stays with each project: the group has no commits.
/// The coding keys are part of the stored settings: do not rename them.
public struct FolderGroup: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    public var name: String
    /// The folders of the group, by path: main checkouts or worktrees.
    public var paths: [String]
    /// The folder name after a rename. The path of the group stays, and with it its settings and its editor.
    /// `nil`: the folder name comes from `name`.
    public var folder: String?

    public init(id: UUID = UUID(), name: String, paths: [String]) {
        self.id = id
        self.name = name
        self.paths = paths
    }

    /// The group with a new name and new folders. It keeps its folder.
    public func edited(name: String, paths: [String]) -> FolderGroup {
        var group = self
        group.folder = folder ?? Self.folderName(self.name)
        group.name = name.trimmingCharacters(in: .whitespaces)
        group.paths = paths
        return group
    }

    /// `~/Library/Application Support/CodeGrail/groups`: the folders of the groups.
    public static var standardRoot: String { AppFolders.applicationSupport.appendingPathComponent("groups").path }

    /// The folder name of a group: its name without spaces at the ends, and `-` in place of `/` and `:`.
    static func folderName(_ name: String) -> String {
        String(name.trimmingCharacters(in: .whitespaces).map { $0 == "/" || $0 == ":" ? "-" : $0 })
    }

    /// The problem of the name of a group, or `nil`. Each group has its own folder and its own name.
    /// `existing` are the other groups.
    public static func nameError(_ name: String, existing: [FolderGroup]) -> String? {
        let folder = folderName(name)
        if folder.isEmpty || folder.hasPrefix(".") { return "Type a name that does not start with a dot." }
        if existing.contains(where: { [folderName($0.name), $0.folder].contains { $0?.lowercased() == folder.lowercased() } }) {
            return "A group with this name exists."
        }
        return nil
    }

    /// The group as a folder that the app opens, in `root`. A folder that is gone is not in it.
    public func target(root: String = FolderGroup.standardRoot, projects: [Project]) -> EditorTarget {
        let all = projects.flatMap { [$0.mainCheckout] + $0.worktrees }
        let path = root + "/" + (folder ?? Self.folderName(name))
        return EditorTarget(path: path, name: name, branch: nil, kind: .group, projectPath: path,
                            members: paths.compactMap { path in all.first { $0.path == path } })
    }

    /// The name of the link of each folder: the folder name, with a number when two folders have the same name.
    public static func linkNames(_ paths: [String]) -> [(name: String, path: String)] {
        var used: Set<String> = []
        return paths.map { path in
            let base = (path as NSString).lastPathComponent
            var name = base
            var number = 2
            while used.contains(name) {
                name = "\(base)-\(number)"
                number += 1
            }
            used.insert(name)
            return (name, path)
        }
    }

    /// Makes the folder of the group with a link to each of its folders. It replaces the old links and keeps all other files.
    public static func writeLinks(of group: EditorTarget, fileManager: FileManager = .default) throws {
        try fileManager.createDirectory(atPath: group.path, withIntermediateDirectories: true)
        for name in try fileManager.contentsOfDirectory(atPath: group.path) {
            let path = group.path + "/" + name
            if (try? fileManager.destinationOfSymbolicLink(atPath: path)) != nil { try fileManager.removeItem(atPath: path) }
        }
        for link in linkNames(group.members.map(\.path)) {
            try fileManager.createSymbolicLink(atPath: group.path + "/" + link.name, withDestinationPath: link.path)
        }
    }
}
