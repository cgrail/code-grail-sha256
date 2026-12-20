import Foundation

public enum WorktreePlanError: Error, Equatable, LocalizedError {
    case emptyBranch
    case invalidBranch(String)
    case folderExists(String)
    case branchExists(String)

    public var errorDescription: String? {
        switch self {
        case .emptyBranch: return "Enter a branch name."
        case .invalidBranch(let name): return "\"\(name)\" is not a valid branch name."
        case .folderExists(let path): return "The folder \(path) already exists."
        case .branchExists(let name): return "The branch \(name) already exists. Pick it under Existing Branch."
        }
    }
}

/// The git command and folder for a new worktree.
public struct WorktreePlan: Equatable, Sendable {
    public let folderName: String
    public let path: String
    public let gitArguments: [String]
}

/// Plans `git worktree add` and `git worktree remove` for the workspace layout.
public enum WorktreePlanner {
    /// Folder name of a worktree: the project name and the branch, for example `project1-feature-login`
    /// for the branch `feature/login`.
    public static func folderName(project: String, branch: String) -> String {
        let safeBranch = branch.map { char -> Character in
            char.isLetter || char.isNumber || char == "-" || char == "_" || char == "." ? char : "-"
        }
        return project + "-" + String(safeBranch)
    }

    /// Plans a new worktree in `<root>/worktrees`.
    /// - Parameters:
    ///   - createBranch: `true` creates `branch` from `baseRef`. `false` checks out the existing `branch`.
    ///   - folderExists: tells if a path already exists.
    public static func plan(
        project: Project,
        rootPath: String,
        branch rawBranch: String,
        createBranch: Bool,
        baseRef: String?,
        folderExists: (String) -> Bool
    ) throws -> WorktreePlan {
        let branch = rawBranch.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !branch.isEmpty else { throw WorktreePlanError.emptyBranch }
        guard isValidBranch(branch) else { throw WorktreePlanError.invalidBranch(branch) }

        let name = folderName(project: project.name, branch: branch)
        let path = rootPath + "/" + WorkspaceLayout.worktreesFolderName + "/" + name
        guard !folderExists(path) else { throw WorktreePlanError.folderExists(path) }

        var arguments = ["worktree", "add"]
        if createBranch {
            arguments += ["-b", branch, path]
            if let baseRef, !baseRef.isEmpty { arguments.append(baseRef) }
        } else {
            arguments += [path, branch]
        }
        return WorktreePlan(folderName: name, path: path, gitArguments: HostGit.arguments(in: project.path, arguments))
    }

    /// The error for a new branch whose name a local or remote branch in `existing` already has, else nil.
    public static func newBranchError(_ rawBranch: String, existing: [String]) -> WorktreePlanError? {
        let branch = rawBranch.trimmingCharacters(in: .whitespacesAndNewlines)
        return existing.contains(branch) ? .branchExists(branch) : nil
    }

    /// Arguments for `git worktree remove`. Without `force`, git refuses when the worktree has changes.
    /// With `force`, git deletes the changes too.
    public static func removeArguments(for target: EditorTarget, force: Bool = false) -> [String] {
        HostGit.arguments(in: target.projectPath, ["worktree", "remove"] + (force ? ["--force"] : []) + [target.path])
    }

    /// A short subset of the rules of `git check-ref-format`.
    static func isValidBranch(_ branch: String) -> Bool {
        let forbidden: [String] = [" ", "..", "~", "^", ":", "?", "*", "[", "\\", "@{"]
        if forbidden.contains(where: { branch.contains($0) }) { return false }
        if branch.hasPrefix("-") || branch.hasPrefix("/") || branch.hasSuffix("/") { return false }
        if branch.hasSuffix(".lock") || branch.hasSuffix(".") { return false }
        return true
    }
}
