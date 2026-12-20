import Foundation

/// An action of **Open Quickly**: type `>` to find it, like the command palette of VS Code.
public enum QuickAction: Hashable, Sendable {
    case showHome
    case show(WorkView)
    case refresh
    case cloneProject
    case newBranch, checkOutBranch, checkOutPullRequest
    case newContainerTerminal, newMacTerminal
    case askClaude
    case checkRequirements

    public var title: String {
        switch self {
        case .showHome: return "Show Home"
        case .show(let view): return "Show \(view.title)"
        case .refresh: return "Refresh Projects"
        case .cloneProject: return "Clone from GitHub…"
        case .newBranch: return "New Branch…"
        case .checkOutBranch: return "Check Out Branch…"
        case .checkOutPullRequest: return "Check Out Pull Request…"
        case .newContainerTerminal: return "New Container Terminal"
        case .newMacTerminal: return "New Mac Terminal"
        case .askClaude: return "Ask Claude…"
        case .checkRequirements: return "Check Requirements…"
        }
    }

    /// The actions that the selection can do. `views` are the views at the top of the window.
    /// `containerTerminal` and `macTerminal` are `true` when the selection can open that terminal.
    /// `hasPullRequests` is `true` when the project of the selection has open pull requests.
    public static func available(views: [WorkView], hasProjects: Bool, hasPullRequests: Bool = false,
                                 containerTerminal: Bool, macTerminal: Bool) -> [QuickAction] {
        [.showHome] + views.map(QuickAction.show)
            + (containerTerminal ? [.newContainerTerminal] : []) + (macTerminal ? [.newMacTerminal] : [])
            + [.refresh, .cloneProject]
            + (hasProjects ? [.newBranch, .checkOutBranch] : []) + (hasProjects && hasPullRequests ? [.checkOutPullRequest] : [])
            + [.askClaude, .checkRequirements]
    }
}

extension QuickOpen {
    /// The query without its `>` when the query finds actions, else `nil`.
    public static func actionQuery(_ query: String) -> String? {
        query.hasPrefix(">") ? String(query.dropFirst()) : nil
    }

    /// The lines of `actions`, for `matches(_:query:limit:)`.
    public static func items(of actions: [QuickAction]) -> [QuickOpenItem] {
        actions.map { QuickOpenItem(kind: .action, title: $0.title, detail: "", selection: "", file: nil, action: $0) }
    }
}
