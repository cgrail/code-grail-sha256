import Foundation

/// The order of the projects that the user sets with drag and drop in the sidebar.
extension AppSettings {
    /// `projects` in the order of the user. Projects without a place come last and keep their order.
    public func ordered(_ projects: [Project]) -> [Project] {
        let placed = projectOrder.compactMap { path in projects.first { $0.path == path } }
        return placed + projects.filter { !projectOrder.contains($0.path) }
    }

    /// Moves the project of the sidebar row `source` in front of the first project at or below the row `destination`.
    /// - Parameters:
    ///   - rows: the project path of each project row of the sidebar, `nil` for the other rows.
    ///   - projects: all projects in the order of now, also the ones that the filter of the sidebar hides.
    public mutating func moveProject(rows: [String?], from source: Int, to destination: Int, projects: [Project]) {
        guard let moved = rows[source] else { return }
        let next = rows[destination...].compactMap { $0 }.first
        guard next != moved else { return }
        var paths = projects.map(\.path).filter { $0 != moved }
        paths.insert(moved, at: next.flatMap(paths.firstIndex) ?? paths.endIndex)
        // The projects of another workspace folder keep their places.
        projectOrder = paths + projectOrder.filter { !paths.contains($0) }
    }
}
