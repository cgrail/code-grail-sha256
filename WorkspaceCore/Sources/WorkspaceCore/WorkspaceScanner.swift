import Foundation

/// Reads folders on disk. The app uses `FileManager`; tests use a fake.
public protocol FolderReader: Sendable {
    /// Names of the subfolders of `path`, without hidden folders.
    func subfolderNames(of path: String) -> [String]
    /// `true` when `path` exists and is a folder.
    func isFolder(_ path: String) -> Bool
}

public struct FileManagerFolderReader: FolderReader {
    public init() {}

    public func subfolderNames(of path: String) -> [String] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: path)) ?? []
        return names.filter { !$0.hasPrefix(".") && isFolder(path + "/" + $0) }
    }

    public func isFolder(_ path: String) -> Bool {
        var isDirectory: ObjCBool = false
        return FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory) && isDirectory.boolValue
    }
}

/// Finds the projects in a workspace root and asks git for their worktrees.
///
/// Expected layout:
/// ```
/// <root>/project1            main checkout with .git folder
/// <root>/project2
/// <root>/worktrees/project1-main
/// ```
public struct WorkspaceScanner: Sendable {
    let runner: CommandRunner
    let folders: FolderReader

    public init(runner: CommandRunner, folders: FolderReader = FileManagerFolderReader()) {
        self.runner = runner
        self.folders = folders
    }

    /// - Parameter rootPath: the workspace root. If it is a project itself, its parent folder is the root.
    public func scan(rootPath: String) async throws -> WorkspaceSnapshot {
        var root = Self.normalized(rootPath)
        if folders.isFolder(root + "/.git") {
            root = (root as NSString).deletingLastPathComponent
        }
        var projects: [Project] = []
        let names = folders.subfolderNames(of: root)
            .filter { $0 != WorkspaceLayout.worktreesFolderName }
            .sorted { $0.localizedStandardCompare($1) == .orderedAscending }

        for name in names {
            let projectPath = root + "/" + name
            // A worktree has a .git file, a main checkout has a .git folder.
            guard folders.isFolder(projectPath + "/.git") else { continue }
            let result = try await runner.runChecked("git", HostGit.arguments(in: projectPath, ["worktree", "list", "--porcelain"]))
            // Without an `origin`, git ends with 1.
            let origin = try? await runner.run("git", HostGit.arguments(in: projectPath, ["config", "--get", "remote.origin.url"]))
            projects.append(Self.project(name: name, path: projectPath, entries: WorktreeListParser.parse(result.output),
                                         remote: origin.flatMap { ProjectRemote(address: $0.output) }))
        }
        return WorkspaceSnapshot(rootPath: root, projects: projects)
    }

    static func project(name: String, path: String, entries: [WorktreeEntry], remote: ProjectRemote? = nil) -> Project {
        let mainBranch = entries.first(where: { normalized($0.path) == path })?.branch
        let main = EditorTarget(path: path, name: name, branch: mainBranch, kind: .mainCheckout, projectPath: path)
        let worktrees = entries
            .filter { normalized($0.path) != path && !$0.isBare }
            .map { entry -> EditorTarget in
                let worktreePath = normalized(entry.path)
                let folderName = (worktreePath as NSString).lastPathComponent
                return EditorTarget(path: worktreePath, name: folderName, branch: entry.branch,
                                    kind: .worktree, projectPath: path)
            }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        return Project(name: name, path: path, mainCheckout: main, worktrees: worktrees, remote: remote)
    }

    /// Removes a trailing slash so that paths compare equal.
    static func normalized(_ path: String) -> String {
        var result = path
        while result.count > 1 && result.hasSuffix("/") { result.removeLast() }
        return result
    }
}
