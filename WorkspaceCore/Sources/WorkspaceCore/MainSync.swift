import Foundation

/// How a branch stands against the main branch of its project.
public struct MainStatus: Codable, Equatable, Sendable {
    /// The default branch of `origin`, for example `origin/main`.
    public let main: String
    public let sync: BranchSync
    /// The paths of the files that are not committed, also new files.
    public let changedFiles: [String]

    public var hasChanges: Bool { !changedFiles.isEmpty }

    public init(main: String, sync: BranchSync, changedFiles: [String]) {
        self.main = main
        self.sync = sync
        self.changedFiles = changedFiles
    }

    /// Why `action` cannot run now, or `nil` when it can. Reset can always run when the branch or its files
    /// differ from the main branch. Changed files block all other actions.
    public func blocker(for action: MainSyncAction) -> String? {
        if action == .reset || action == .resetAndClean {
            return hasChanges || sync.ahead > 0 || sync.behind > 0 ? nil : "The branch and its files are the same as \(main)."
        }
        if hasChanges { return "Commit the changes first, or reset them." }
        switch action {
        case .update:
            if sync.ahead > 0 { return "The branch has own commits. Rebase, merge or reset it." }
            if sync.behind == 0 { return "The branch has all commits of \(main)." }
        case .rebase, .merge:
            if sync.ahead == 0 { return "The branch has no own commits. Update it." }
            if sync.behind == 0 { return "The branch has all commits of \(main)." }
        case .reset, .resetAndClean:
            break
        }
        return nil
    }
}

/// A way to bring a branch up to date with the main branch.
public enum MainSyncAction: String, CaseIterable, Codable, Sendable {
    /// Moves the branch forward. Only for a branch without own commits.
    case update
    case rebase
    case merge
    /// Moves the branch to the main branch and removes the changed files. The own commits leave the branch.
    case reset
    /// Like `reset`, and also removes the files that git ignores.
    case resetAndClean

    public func title(main: String) -> String {
        switch self {
        case .update: return "Update to \(main)"
        case .rebase: return "Rebase on \(main)"
        case .merge: return "Merge \(main)"
        case .reset: return "Reset to \(main)…"
        case .resetAndClean: return "Reset and Delete Ignored Files"
        }
    }

    /// The git commands, and the command that undoes them when one stops, for example on a conflict.
    func commands(main: String) -> (run: [[String]], abort: [String]?) {
        switch self {
        case .update: return ([["merge", "--ff-only", main]], nil)
        case .rebase: return ([["rebase", main]], ["rebase", "--abort"])
        case .merge: return ([["merge", "--no-edit", main]], ["merge", "--abort"])
        // `reset --hard` keeps new files. `clean` removes them, but keeps the ignored files.
        case .reset: return ([["reset", "--hard", main], ["clean", "-fd"]], nil)
        case .resetAndClean: return ([["reset", "--hard", main], ["clean", "-dxf"]], nil)
        }
    }
}

extension GitSync {
    /// The default branch of `origin` for the repository in `path`, for example `origin/main`.
    public func mainBranch(in path: String) async -> String {
        // `origin/HEAD` exists only in clones. shortcut: other repositories use `origin/main`; read the remote when that fails.
        let head = try? await runner.run("git", HostGit.arguments(in: path, ["symbolic-ref", "--short", "refs/remotes/origin/HEAD"]))
        let name = head?.output.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return head?.succeeded == true && !name.isEmpty ? name : "origin/main"
    }

    /// `nil` when git fails, for example when the main branch is not fetched.
    public func mainStatus(of target: EditorTarget) async -> MainStatus? {
        let main = await mainBranch(in: target.path)
        guard let sync = await status(of: target, against: main),
              let changes = try? await runner.run("git", HostGit.arguments(in: target.path, ["status", "--porcelain"])),
              changes.succeeded else { return nil }
        let files = changes.output.split(separator: "\n").map { String($0.dropFirst(3)) }
        return MainStatus(main: main, sync: sync, changedFiles: files)
    }

    /// Runs `action` in the worktree. If git stops, for example on a conflict, it undoes the action,
    /// so that the worktree is as before, and throws the error of git.
    public func sync(_ target: EditorTarget, with main: String, _ action: MainSyncAction) async throws {
        let commands = action.commands(main: main)
        do {
            for command in commands.run {
                try await runner.runChecked("git", HostGit.arguments(in: target.path, command))
            }
        } catch {
            if let abort = commands.abort {
                _ = try? await runner.run("git", HostGit.arguments(in: target.path, abort))
            }
            throw error
        }
    }
}
