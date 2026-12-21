import Foundation

/// A macOS image of Cirrus Labs for the VMs of a project: a version of macOS and an edition.
/// Only the editions with the guest agent of Tart work, because the app runs its commands with `tart exec`.
/// The vanilla images have no guest agent.
public struct VMImage: Hashable, Sendable, Identifiable {
    public enum Version: String, CaseIterable, Sendable {
        case goldenGate = "golden-gate"
        case tahoe

        public var title: String { self == .goldenGate ? "macOS 27 Golden Gate" : "macOS 26 Tahoe" }
    }

    public enum Edition: String, CaseIterable, Sendable {
        /// macOS with Homebrew, git, Node and other command line tools.
        case base
        /// `base` with Xcode and the simulators.
        case xcode

        public var title: String { self == .base ? "with Homebrew" : "with Xcode" }
    }

    public let version: Version
    public let edition: Edition

    public init(version: Version, edition: Edition) {
        self.version = version
        self.edition = edition
    }

    /// The image of `reference`, or `standard` for an unknown one.
    public init(reference: String) {
        self = Self.all.first { $0.reference == reference } ?? .standard
    }

    public var id: String { reference }
    public var reference: String { "ghcr.io/cirruslabs/macos-\(version.rawValue)-\(edition.rawValue):latest" }
    /// For example "macOS 27 Golden Gate with Homebrew".
    public var title: String { version.title + " " + edition.title }

    /// The download in GB, from the registry in December 2026. The disk of a VM is some 20% larger.
    /// shortcut: fixed numbers; read the layer sizes of the manifest if the images grow a lot.
    public var downloadGB: Int {
        switch (version, edition) {
        case (.goldenGate, .base): 34
        case (.goldenGate, .xcode): 70
        case (.tahoe, .base): 27
        case (.tahoe, .xcode): 71
        }
    }

    /// The newest macOS first, and in each version the smaller edition first.
    public static let all = Version.allCases.flatMap { version in Edition.allCases.map { VMImage(version: version, edition: $0) } }
    /// The newest macOS with Homebrew: half the download of the edition with Xcode.
    public static let standard = VMImage(version: .goldenGate, edition: .base)
}
