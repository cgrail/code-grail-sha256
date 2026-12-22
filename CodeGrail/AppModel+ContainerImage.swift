import WorkspaceCore

/// The images of the containers.
extension AppModel {
    func containerImage(of target: EditorTarget) -> ContainerImage {
        settings.containerImage(projectPath: target.projectPath, detected: ToolDetection.versions(in: target.path))
    }

    /// The images of all folders that run in a container.
    var usedImages: Set<ContainerImage> {
        let folders = (snapshot?.projects ?? []).flatMap { [$0.mainCheckout] + $0.worktrees } + (snapshot?.groups ?? [])
        return Set(folders.filter(settings.usesContainer).map(containerImage))
    }

    func setLinuxSystem(_ system: LinuxSystem, projectPath: String) {
        settings.setLinuxSystem(system, projectPath: projectPath)
        restartEditors(projectPath: projectPath, runtime: .container)
    }

    func setToolChoice(_ choice: String?, for tool: DevTool, projectPath: String) {
        settings.setToolChoice(choice, for: tool, projectPath: projectPath)
        restartEditors(projectPath: projectPath, runtime: .container)
    }

    /// Starts the editors of the project in `runtime` that run again, for a setting that applies at the start.
    func restartEditors(projectPath: String, runtime: FolderRuntime) {
        for path in sessions.keys {
            guard let target = snapshot?.target(withPath: path), target.projectPath == projectPath,
                  settings.runtime(target) == runtime else { continue }
            restartEditor(for: target)
        }
    }
}
