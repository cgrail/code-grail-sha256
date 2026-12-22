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
