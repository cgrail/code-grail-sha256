import Foundation

/// The disk space of a project on the Mac: its folders, and the data volumes of the containers of its folders.
public struct ProjectDiskUsage: Codable, Equatable, Sendable {
    /// Bytes of the main checkout and the worktrees.
    public var folders: Int64
    /// Bytes of the data volumes, by target path. A target without a volume has no entry.
    public var volumes: [String: Int64]

    public init(folders: Int64, volumes: [String: Int64]) {
        self.folders = folders
        self.volumes = volumes
    }

    public var volumesTotal: Int64 { volumes.values.reduce(0, +) }

    /// The data volumes of the targets of `project` whose container does not run. Only these volumes can go.
    public func deletableVolumes(of project: Project, running: Set<String>) -> [String] {
        ([project.mainCheckout] + project.worktrees)
            .filter { volumes[$0.path] != nil && !running.contains($0.path) }
            .map(ContainerSpec.dataVolumeName)
    }
}

/// The disk space of the projects, and of the data volumes of folders that are gone.
public struct WorkspaceDiskUsage: Codable, Equatable, Sendable {
    /// By project path.
    public var projects: [String: ProjectDiskUsage]
    /// Bytes of the data volumes of no folder of the projects, by volume name. For example, the folder of a removed worktree.
    public var unusedVolumes: [String: Int64]
    /// Bytes of the macOS images that Tart downloaded, or `nil` without Tart. `DiskUsage` does not read it.
    public var imageBytes: Int64?
    /// The container images that no folder uses, or `nil` without the `container` tool. `DiskUsage` does not read it.
    public var unusedImages: UnusedImages?

    public init(projects: [String: ProjectDiskUsage], unusedVolumes: [String: Int64]) {
        self.projects = projects
        self.unusedVolumes = unusedVolumes
    }
}

/// Measures the disk space of projects and deletes the data volumes of their containers.
public struct DiskUsage: Sendable {
    private let runner: CommandRunner

    public init(runner: CommandRunner) {
        self.runner = runner
    }

    public func usage(of projects: [Project]) async -> WorkspaceDiskUsage {
        let sources = await volumeSources()
        let targets = projects.flatMap { [$0.mainCheckout] + $0.worktrees }
        let used = Set(targets.map(ContainerSpec.dataVolumeName))
        let unused = sources.filter {
            $0.key.hasPrefix(ContainerSpec.namePrefix) && $0.key.hasSuffix("-data") && !used.contains($0.key)
        }
        let volumePaths = targets.compactMap { target in
            sources[ContainerSpec.dataVolumeName(for: target)].map { (target.path, $0) }
        }
        let sizes = await bytes(of: targets.map(\.path) + volumePaths.map(\.1) + unused.values.sorted())
        let volumes = Dictionary(volumePaths.map { ($0.0, sizes[$0.1] ?? 0) }, uniquingKeysWith: +)
        return WorkspaceDiskUsage(
            projects: Dictionary(projects.map { project in
                let paths = ([project.mainCheckout] + project.worktrees).map(\.path)
                return (project.path, ProjectDiskUsage(folders: paths.reduce(0) { $0 + (sizes[$1] ?? 0) },
                                                      volumes: volumes.filter { paths.contains($0.key) }))
            }, uniquingKeysWith: { first, _ in first }),
            unusedVolumes: unused.mapValues { sizes[$0] ?? 0 })
    }

    /// The bytes of the container of `target`: its Linux system with all changes, and its data volume. `nil` when it does not exist.
    public func containerBytes(of target: EditorTarget) async -> Int64? {
        guard let volume = await volumeSources()[ContainerSpec.dataVolumeName(for: target)] else { return nil }
        // The tool gives no path for a container. Its folders are `volumes/<name>/volume.img` and `containers/<name>/rootfs.ext4`.
        let root = URL(fileURLWithPath: volume).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let system = root.appendingPathComponent("containers/\(ContainerSpec.containerName(for: target))/rootfs.ext4").path
        let sizes = await bytes(of: [system, volume])
        return sizes[system].map { $0 + (sizes[volume] ?? 0) }
    }

    /// Deletes the data volumes with these names. The container of a volume must not run.
    /// The next start of a target makes a new, empty volume.
    public func deleteVolumes(named names: [String]) async throws {
        guard !names.isEmpty else { return }
        try await runner.runChecked(ContainerManager.tool, ["volume", "delete"] + names)
    }

    /// Packs the git objects of `project` and removes the objects that no branch uses any more.
    /// The worktrees keep their objects in the project, so one run cleans them too.
    public func collectGarbage(in project: Project) async throws {
        try await runner.runChecked("git", HostGit.arguments(in: project.path, ["gc", "--quiet"]))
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
