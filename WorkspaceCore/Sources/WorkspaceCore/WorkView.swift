import Foundation

/// What the app shows for a project or worktree: an overview, the editor, a terminal or the git history. The editor and the terminal run in its container.
public enum WorkView: String, Codable, CaseIterable, Sendable {
    case overview
    case editor
    case terminal
    case network
    case history
    case github
    /// The screen of a macOS VM.
    case vm

    /// The views that a project can open in. The others are for a look at the container.
    public static let openable: [WorkView] = [.editor, .terminal]

    /// The views that the user can hide in the settings. They lose their tab and their shortcut.
    /// Like **Network**, a link in a card still opens them.
    public static let hideable: [WorkView] = [.editor, .history, .github]

    /// The views at the top of the window, in order, without the views in `hidden`.
    /// A project page has only **Overview** and **Git**, of its main checkout. A folder in a VM also has **VM** after **VS Code**.
    public static func tabs(isProject: Bool, vm: Bool = false, hidden: [WorkView] = []) -> [WorkView] {
        let all: [WorkView] = isProject ? [.overview, .history] : [.overview, .editor] + (vm ? [.vm] : []) + [.terminal, .history, .github]
        return all.filter { !hidden.contains($0) }
    }

    /// The number of the shortcut ⌘1 to ⌘6 that shows the view: its place in `tabs`. **Network** has none.
    public func shortcutNumber(in tabs: [WorkView]) -> Int? {
        tabs.firstIndex(of: self).map { $0 + 1 }
    }

    /// The title at the top of the window, with its shortcut, like "VS Code ⌘2".
    public func tabTitle(changedFiles: Int, unpushed: Int = 0, in tabs: [WorkView]) -> String {
        let title = title(changedFiles: changedFiles, unpushed: unpushed)
        guard let number = shortcutNumber(in: tabs) else { return title }
        return "\(title) ⌘\(number)"
    }

    public var title: String {
        switch self {
        case .overview: return "Overview"
        case .editor: return "VS Code"
        case .terminal: return "Terminal"
        case .network: return "Network"
        case .history: return "Git"
        case .github: return "GitHub"
        case .vm: return "VM"
        }
    }

    /// The title at the top of the window. **Git** shows the number of changed files that are not committed,
    /// and the number of commits that are not pushed, like "Git (3) 1↑".
    public func title(changedFiles: Int, unpushed: Int = 0) -> String {
        guard self == .history else { return title }
        return [title, WorkingChanges.badge(count: changedFiles).map { "(\($0))" }, unpushed > 0 ? "\(unpushed)↑" : nil]
            .compactMap { $0 }
            .joined(separator: " ")
    }

    /// The tab is bold when it has a count, so that the user sees work that is not committed or not pushed.
    public func isMarked(changedFiles: Int, unpushed: Int) -> Bool {
        self == .history && (changedFiles > 0 || unpushed > 0)
    }

    /// The view of a selection. A project page has only **Overview** and **Git**, of its main checkout.
    /// A target shows the view that the user picked, else the default view, else VS Code.
    /// In place of a default view in `hidden`, it shows the first view that a project can open in, else **Overview**.
    public static func shown(picked: WorkView?, default defaultView: WorkView?, isProject: Bool, hidden: [WorkView] = []) -> WorkView {
        if isProject { return picked == .history ? .history : .overview }
        if let picked { return picked }
        let view = defaultView ?? .editor
        return hidden.contains(view) ? openable.first { !hidden.contains($0) } ?? .overview : view
    }
}
