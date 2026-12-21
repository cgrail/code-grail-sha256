import Foundation

/// If the container or VM of a folder starts when the user selects the folder or the app starts.
/// A container starts by default. A VM needs more memory and time, so by default it starts only with **Start**.
/// A folder on the Mac always starts.
extension AppSettings {
    public func startsAutomatically(_ target: EditorTarget) -> Bool {
        startsAutomatically(projectPath: target.projectPath, runtime: runtime(target))
    }

    public func startsAutomatically(projectPath: String, runtime: FolderRuntime) -> Bool {
        switch runtime {
        case .mac: true
        case .container: !projectsWithoutAutoStart.contains(projectPath)
        case .vm: projectsWithVMAutoStart.contains(projectPath)
        }
    }

    public mutating func setStartsAutomatically(_ starts: Bool, projectPath: String, runtime: FolderRuntime) {
        switch runtime {
        case .mac: break
        case .container: Self.set(!starts, path: projectPath, in: &projectsWithoutAutoStart)
        case .vm: Self.set(starts, path: projectPath, in: &projectsWithVMAutoStart)
        }
    }
}
