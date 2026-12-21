import Foundation

/// The memory of the containers and VMs of a project. A project without its own value gets `memoryGB` of the settings.
extension AppSettings {
    /// The values that the app accepts, in GB.
    public static let memoryRangeGB = 1...64
    /// The memory that **Add 2 GB** adds, in GB.
    public static let memoryStepGB = 2

    public func memoryGB(projectPath: String) -> Int {
        projectMemoryGB[projectPath] ?? memoryGB
    }

    /// A container or VM gets the new value when it starts again.
    public mutating func setMemoryGB(_ gb: Int, projectPath: String) {
        projectMemoryGB[projectPath] = min(max(gb, Self.memoryRangeGB.lowerBound), Self.memoryRangeGB.upperBound)
    }
}

extension ContainerStats {
    /// `true` when the programs use 90% or more of the memory, so that the app offers more.
    public var memoryIsNearlyFull: Bool {
        memoryLimitBytes > 0 && memoryBytes * 10 >= memoryLimitBytes * 9
    }
}
