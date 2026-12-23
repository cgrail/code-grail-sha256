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

    /// The views that the user can hide and move in the settings, in the standard order. A hidden view loses its tab and its shortcut.
    /// Like **Network**, a link in a card still opens them.
    public static let hideable: [WorkView] = [.editor, .terminal, .history, .github]

    /// The views at the top of the window, without the views in `hidden`. **Overview** is first, then the views of `order`.
    /// A project page has only **Overview** and **Git**, of its main checkout. A folder in a VM also has **VM** after **VS Code**.
    /// A group has no git data, so it has no **Git** and no **GitHub**.
    public static func tabs(isProject: Bool, vm: Bool = false, group: Bool = false, hidden: [WorkView] = [],
                            order: [WorkView] = hideable) -> [WorkView] {
        let all: [WorkView] = isProject ? [.overview, .history]
            : [.overview] + order.filter { !group || ![.history, .github].contains($0) }.flatMap { $0 == .editor && vm ? [.editor, .vm] : [$0] }
        return all.filter { !hidden.contains($0) }
    }

    /// The number of the shortcut ⌘1 to ⌘6 that shows the view: its place in `tabs`. **Network** has none.
    public func shortcutNumber(in tabs: [WorkView]) -> Int? {
        tabs.firstIndex(of: self).map { $0 + 1 }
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

    /// The counts of a tab at the top of the window, or `nil`. **Git** shows the number of changed files that are not committed,
    /// and the number of commits that are not pushed, like "(3) 1↑".
    public func counts(changedFiles: Int, unpushed: Int) -> String? {
        guard self == .history else { return nil }
        let parts = [WorkingChanges.badge(count: changedFiles).map { "(\($0))" }, unpushed > 0 ? "\(unpushed)↑" : nil].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " ")
    }

    /// The default view of a folder: **Overview** while its container, VM or local editor does not run or still starts,
    /// else the view of the settings. `staysOnOverview` is `true` when the start ended while the user looked at **Overview**.
    public static func defaultView(setting: WorkView?, runs: Bool, staysOnOverview: Bool = false) -> WorkView? {
        runs && !staysOnOverview ? setting : .overview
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

extension AppSettings {
    /// The views of `WorkView.hideable` in the order of the user. A view that the saved order does not have comes last.
    public var orderedViews: [WorkView] {
        let saved = viewOrder.filter(WorkView.hideable.contains)
        return saved + WorkView.hideable.filter { !saved.contains($0) }
    }

    /// Moves `view` in front of `next`, or to the end without `next`.
    public mutating func moveView(_ view: WorkView, before next: WorkView?) {
        guard view != next else { return }
        var views = orderedViews.filter { $0 != view }
        views.insert(view, at: next.flatMap(views.firstIndex) ?? views.endIndex)
        viewOrder = views
    }
}
