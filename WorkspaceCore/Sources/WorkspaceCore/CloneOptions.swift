import Foundation

/// The settings of a project that **Clone** sets before the app opens the project the first time.
public struct CloneOptions: Equatable, Sendable {
    /// A new runtime gets its default for `startsAutomatically`.
    public var runtime = FolderRuntime.container { didSet { startsAutomatically = nil } }
    /// `nil` keeps the default of `runtime`: on for a container, off for a VM.
    public var startsAutomatically: Bool?
    public var memoryGB: Int
    /// The main checkout moves forward to its upstream branch after each fetch, when no file is changed.
    public var updatesAutomatically = false

    public init(memoryGB: Int) {
        self.memoryGB = memoryGB
    }

    /// The value that the switch shows and that `apply` sets.
    public var startsAutomaticallyShown: Bool {
        startsAutomatically ?? AppSettings.defaults.startsAutomatically(projectPath: "", runtime: runtime)
    }
}

extension AppSettings {
    /// The options that **Clone** shows first.
    public var cloneOptions: CloneOptions { CloneOptions(memoryGB: memoryGB) }

    /// Sets the options for the new project in `projectPath`. The main checkout has the path of the project.
    public mutating func apply(_ options: CloneOptions, projectPath: String) {
        setRuntime(options.runtime, projectPath: projectPath)
        setStartsAutomatically(options.startsAutomaticallyShown, projectPath: projectPath, runtime: options.runtime)
        if options.memoryGB != memoryGB { setMemoryGB(options.memoryGB, projectPath: projectPath) }
        setUpdatesAutomatically(options.updatesAutomatically, path: projectPath)
    }
}
