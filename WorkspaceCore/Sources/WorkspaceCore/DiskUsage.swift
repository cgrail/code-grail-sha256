import Foundation

/// The disk space of a project on the Mac: its folders, and the data volumes of the containers of its folders.
public struct ProjectDiskUsage: Equatable, Sendable {
    /// Bytes of the main checkout and the worktrees.
    public var folders: Int64
    /// Bytes of the data volumes, by target path. A target without a volume has no entry.
    public var volumes: [String: Int64]

    public init(folders: Int64, volumes: [String: Int64]) {
        self.folders = folders
        self.volumes = volumes
    }

    public var volumesTotal: Int64 { volumes.values.reduce(0, +) }

    /// The targets of `project` with a data volume and no container that runs. Only their volumes can go.
    public func deletableTargets(of project: Project, running: Set<String>) -> [EditorTarget] {
        ([project.mainCheckout] + project.worktrees).filter { volumes[$0.path] != nil && !running.contains($0.path) }
    }
}

/// Measures the disk space of projects and deletes the data volumes of their containers.
public struct DiskUsage: Sendable {
    private let runner: CommandRunner

    public init(runner: CommandRunner) {
        self.runner = runner
    }

    public func usage(of project: Project) async -> ProjectDiskUsage {
        let targets = [project.mainCheckout] + project.worktrees
        let sources = await volumeSources()
        let volumePaths = targets.compactMap { target in
            sources[ContainerSpec.dataVolumeName(for: target)].map { (target.path, $0) }
        }
        let sizes = await bytes(of: targets.map(\.path) + volumePaths.map(\.1))
        let folders = targets.reduce(Int64(0)) { $0 + (sizes[$1.path] ?? 0) }
        let volumes = Dictionary(volumePaths.map { ($0.0, sizes[$0.1] ?? 0) }, uniquingKeysWith: +)
        return ProjectDiskUsage(folders: folders, volumes: volumes)
    }

    /// Deletes the data volumes of `targets`. The container of a target must not run.
    /// The next start of a target makes a new, empty volume.
    public func deleteVolumes(of targets: [EditorTarget]) async throws {
        guard !targets.isEmpty else { return }
        try await runner.runChecked(ContainerManager.tool, ["volume", "delete"] + targets.map(ContainerSpec.dataVolumeName))
    }

    /// The image file of each volume on the Mac, by volume name.
    private func volumeSources() async -> [String: String] {
        struct Volume: Decodable {
            struct Configuration: Decodable { let name: String; let source: String }
            let configuration: Configuration
        }
        guard let result = try? await runner.run(ContainerManager.tool, ["volume", "list", "--format", "json"]),
              result.succeeded,
              let volumes = try? JSONDecoder().decode([Volume].self, from: Data(result.output.utf8)) else { return [:] }
        return Dictionary(volumes.map { ($0.configuration.name, $0.configuration.source) }, uniquingKeysWith: { first, _ in first })
    }

    /// The bytes on disk of each path. A volume image is sparse, so its size on disk is less than its file size.
    func bytes(of paths: [String]) async -> [String: Int64] {
        guard !paths.isEmpty, let result = try? await runner.run("du", ["-sk"] + paths) else { return [:] }
        // du gives the status 1 when it cannot read a file in a folder, but it still prints the sizes.
        return Self.parseDu(result.output)
    }

    /// Lines of `du -sk`: kilobytes, a tab and the path.
    static func parseDu(_ output: String) -> [String: Int64] {
        var sizes: [String: Int64] = [:]
        for line in output.split(separator: "\n") {
            let fields = line.split(separator: "\t", maxSplits: 1)
            guard fields.count == 2, let kilobytes = Int64(fields[0]) else { continue }
            sizes[String(fields[1])] = kilobytes * 1024
        }
        return sizes
    }
}
