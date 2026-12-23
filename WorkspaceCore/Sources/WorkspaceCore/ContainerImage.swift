import Foundation

/// The Linux system of a container. All of them install their packages with `apt`, like the `Containerfile` does.
public enum LinuxSystem: String, CaseIterable, Identifiable, Sendable {
    case debian12 = "debian-12"
    case debian13 = "debian-13"
    case ubuntu2404 = "ubuntu-24.04"
    case ubuntu2604 = "ubuntu-26.04"

    public static let standard = LinuxSystem.debian12

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .debian12: "Debian 12"
        case .debian13: "Debian 13"
        case .ubuntu2404: "Ubuntu 24.04 LTS"
        case .ubuntu2604: "Ubuntu 26.04 LTS"
        }
    }

    /// The image on Docker Hub.
    var baseImage: String {
        switch self {
        case .debian12: "debian:bookworm-slim"
        case .debian13: "debian:trixie-slim"
        case .ubuntu2404: "ubuntu:24.04"
        case .ubuntu2604: "ubuntu:26.04"
        }
    }
}

/// An image of the app for containers. The app builds each image when the first container needs it.
public struct ContainerImage: Hashable, Sendable {
    public let system: LinuxSystem
    /// The names of the tools for the install script, like `node@20` or `make`.
    let tools: [String]

    public init(system: LinuxSystem = .standard, tools: [ToolVersion] = []) {
        self.system = system
        self.tools = tools.map(\.installName)
    }

    public static let standard = ContainerImage()

    /// For example `code-grail:35-debian-12-node-20`.
    public var tag: String {
        "code-grail:" + (["\(ImageFiles.version)", system.rawValue] + tools.map { $0.replacingOccurrences(of: "[@:]", with: "-", options: .regularExpression) }).joined(separator: "-")
    }

    /// The arguments of `container build` that the `Containerfile` reads.
    var buildArguments: [String] { ["--build-arg", "BASE_IMAGE=" + system.baseImage, "--build-arg", "TOOLS=" + tools.joined(separator: " ")] }
}
