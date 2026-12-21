import Foundation

/// Where VS Code and the terminal of a folder run.
public enum FolderRuntime: String, CaseIterable, Sendable {
    case mac, container, vm

    public var title: String {
        switch self {
        case .mac: "Mac"
        case .container: "Container"
        case .vm: "VM"
        }
    }
}

extension AppSettings {
    /// The runtime of all folders of the project. A folder can run on the Mac in place of it.
    public func runtime(projectPath: String) -> FolderRuntime {
        if projectsWithoutContainer.contains(projectPath) { return .mac }
        return projectsInVM.contains(projectPath) ? .vm : .container
    }

    public func runtime(_ target: EditorTarget) -> FolderRuntime {
        pathsWithoutContainer.contains(target.path) ? .mac : runtime(projectPath: target.projectPath)
    }

    public mutating func setRuntime(_ runtime: FolderRuntime, projectPath: String) {
        Self.set(runtime == .mac, path: projectPath, in: &projectsWithoutContainer)
        Self.set(runtime == .vm, path: projectPath, in: &projectsInVM)
    }
}
