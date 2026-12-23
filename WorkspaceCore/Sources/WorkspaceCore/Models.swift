import Foundation

/// A folder that the app can open in an editor: the main checkout of a project, one of its worktrees, or a group.
public struct EditorTarget: Codable, Hashable, Identifiable, Sendable {
    public enum Kind: Codable, Hashable, Sendable {
        case mainCheckout
        case worktree
        /// The folder of a `FolderGroup`, with a link to each of its `members`. It has no git data of its own.
        case group
    }

    public var id: String { path }
    /// Absolute path of the folder that the editor opens.
    public let path: String
    /// Folder name, for example `project1-main`.
    public let name: String
    /// Branch name without `refs/heads/`, or `nil` when the HEAD is detached.
    public let branch: String?
    public let kind: Kind
    /// Absolute path of the main checkout that owns the git data. A group has its own path here.
    public let projectPath: String
    /// The folders of a group. Empty for the other kinds.
    public let members: [EditorTarget]

    public init(path: String, name: String, branch: String?, kind: Kind, projectPath: String, members: [EditorTarget] = []) {
        self.path = path
        self.name = name
        self.branch = branch
        self.kind = kind
        self.projectPath = projectPath
        self.members = members
    }

    /// Absolute path of the `.git` folder of the project.
    public var gitDirectoryPath: String { projectPath + "/.git" }

    /// The folders from the Mac that a container or VM of the target needs, at the same path.
    /// A worktree needs the `.git` folder of its project, because its `.git` file points there.
    /// A group needs the folders of its members, because its links point there. A folder in another folder of the list is not in it.
    public var mounts: [String] {
        switch kind {
        case .mainCheckout: return [path]
        case .worktree: return [path, gitDirectoryPath]
        case .group:
            var all: [String] = []
            for mount in [path] + members.flatMap(\.mounts) where !all.contains(mount) { all.append(mount) }
            return all.filter { mount in !all.contains { mount.hasPrefix($0 + "/") } }
        }
    }
}

/// A project folder in the workspace root with its own `.git` folder.
public struct Project: Codable, Hashable, Identifiable, Sendable {
    public var id: String { path }
    public let name: String
    public let path: String
    public let mainCheckout: EditorTarget
    /// Linked worktrees, sorted by name. The main checkout is not in this list.
    public let worktrees: [EditorTarget]
    /// `nil` when the project has no `origin` with a web page.
    public let remote: ProjectRemote?

    public init(name: String, path: String, mainCheckout: EditorTarget, worktrees: [EditorTarget], remote: ProjectRemote? = nil) {
        self.name = name
        self.path = path
        self.mainCheckout = mainCheckout
        self.worktrees = worktrees
        self.remote = remote
    }
}

/// The result of one scan of the workspace root.
public struct WorkspaceSnapshot: Equatable, Sendable {
    public let rootPath: String
    /// Sorted by name after a scan. The app puts them in the order of `AppSettings.ordered(_:)`.
    public var projects: [Project]
    /// The groups of the settings, from `FolderGroup.target`.
    public var groups: [EditorTarget] = []

    public init(rootPath: String, projects: [Project]) {
        self.rootPath = rootPath
        self.projects = projects
    }

    /// Folder that holds all linked worktrees, for example `<root>/worktrees`.
    public var worktreesPath: String { rootPath + "/" + WorkspaceLayout.worktreesFolderName }

    /// The sidebar selection of a project. The main checkout has the same path, so the project gets a prefix.
    public static func selection(ofProject path: String) -> String { "project:" + path }

    /// The project of a sidebar selection from `selection(ofProject:)`, else `nil`.
    public func project(forSelection selection: String) -> Project? {
        guard selection.hasPrefix("project:") else { return nil }
        let path = String(selection.dropFirst("project:".count))
        return projects.first { $0.path == path }
    }

    /// The window title and subtitle for a sidebar selection: the project, and the branch of a main checkout or worktree.
    public func windowTitle(forSelection selection: String?) -> (title: String, subtitle: String) {
        if let selection, let project = project(forSelection: selection) { return (project.name, "") }
        if let selection, let target = target(withPath: selection) {
            let project = projects.first { $0.path == target.projectPath }
            if target.kind == .group { return (target.name, "Group") }
            return (project?.name ?? target.name, target.branch ?? "detached HEAD")
        }
        return ("Code Grail", "")
    }

    public func target(withPath path: String) -> EditorTarget? {
        for project in projects {
            if project.mainCheckout.path == path { return project.mainCheckout }
            if let match = project.worktrees.first(where: { $0.path == path }) { return match }
        }
        return groups.first { $0.path == path }
    }
}

public enum WorkspaceLayout {
    /// Name of the folder in the workspace root that holds the worktrees of all projects.
    public static let worktreesFolderName = "worktrees"
}
