import Foundation

/// The images of the containers.
extension ContainerManager {
    /// Builds the images again, for example to get a new Claude Code version.
    public func rebuild(_ images: Set<ContainerImage>, userID: UInt32, report: @escaping StartReport = { _ in }) async throws {
        try await startSystem(report: report)
        for image in images.sorted(by: { $0.tag < $1.tag }) {
            try await build(image, userID: userID, report: report)
        }
    }

    func exists(_ image: ContainerImage) async throws -> Bool {
        let result = try await runner.runChecked(Self.tool, ["image", "list", "--format", "json"])
        // With the quote: the tag of an image can be the start of another tag.
        return result.output.contains(image.tag + "\"")
    }

    func build(_ image: ContainerImage, userID: UInt32, report: @escaping StartReport) async throws {
        try writeBuildFiles()
        let result = try await runLogged(["build", "--progress", "plain", "--tag", image.tag,
                                          "--build-arg", "USER_UID=\(userID)"] + image.buildArguments
                                         + ["--file", buildFolder.appendingPathComponent("Containerfile").path,
                                            buildFolder.path], report: report)
        try check(result, ["build"])
    }

    private func writeBuildFiles() throws {
        try FileManager.default.createDirectory(at: buildFolder, withIntermediateDirectories: true)
        for (name, content) in ImageFiles.all {
            try content.write(to: buildFolder.appendingPathComponent(name), atomically: true, encoding: .utf8)
        }
    }
}

/// The images of the app that no folder uses, like the ones of older versions.
public struct UnusedImages: Codable, Equatable, Sendable {
    /// For example `code-grail:30`.
    public let tags: [String]
    /// The sizes that the `container` tool gives. Images share layers, so a delete can free less.
    public let bytes: Int64
}

extension ContainerManager {
    /// The images of the app without the ones in `used` and the ones of all containers, also of the containers that stopped.
    public func unusedImages(used: Set<ContainerImage>) async throws -> UnusedImages {
        struct Image: Decodable {
            struct Configuration: Decodable { let name: String }
            struct Variant: Decodable { let size: Int64? }
            let id: String
            let configuration: Configuration
            let variants: [Variant]
        }
        let containers = try await runner.runChecked(Self.tool, ["list", "--all", "--format", "json"]).output
        let list = try await runner.runChecked(Self.tool, ["image", "list", "--format", "json"]).output
        let usedTags = Set(used.map(\.tag))
        let unused = try JSONDecoder().decode([Image].self, from: Data(list.utf8)).compactMap { image -> (tag: String, image: Image)? in
            let tag = image.configuration.name.replacingOccurrences(of: "docker.io/library/", with: "")
            // Up to version 0.3 the app was named Worktree Workspace.
            guard tag.range(of: #"^(code-grail|worktree-workspace):[0-9]+(-|$)"#, options: .regularExpression) != nil,
                  !usedTags.contains(tag), !containers.contains(tag + "\"") else { return nil }
            return (tag, image)
        }
        // Two tags can name one image.
        let sizes = Dictionary(unused.map { ($0.image.id, $0.image.variants.reduce(0) { $0 + ($1.size ?? 0) }) }, uniquingKeysWith: { first, _ in first })
        return UnusedImages(tags: unused.map(\.tag), bytes: sizes.values.reduce(0, +))
    }

    /// Deletes the images of `unusedImages`. When a folder needs one again, its next start builds it.
    public func deleteUnusedImages(used: Set<ContainerImage>) async throws {
        let tags = try await unusedImages(used: used).tags
        guard !tags.isEmpty else { return }
        forgetPreparations(of: tags)
        try await runner.runChecked(Self.tool, ["image", "delete"] + tags)
    }
}
