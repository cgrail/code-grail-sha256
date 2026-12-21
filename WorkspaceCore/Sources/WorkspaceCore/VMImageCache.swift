import Foundation

/// The macOS images that Tart downloaded. Tart keeps one copy of each image, and each VM is a copy-on-write clone of it,
/// so all VMs of an image share one download.
extension TartVM {
    /// The bytes of the downloaded images, or `nil` when Tart is missing or fails.
    public func imageCacheBytes() async -> Int64? {
        guard let result = try? await runner.run(Self.tool, ["list", "--source", "oci", "--format", "json"]), result.succeeded else { return nil }
        struct Entry: Decodable { let Name: String; let Size: Int64 }
        guard let entries = try? JSONDecoder().decode([Entry].self, from: Data(result.output.utf8)) else { return nil }
        // A tag like `:latest` is a link to the entry of its digest, so only the digests count.
        return entries.filter { $0.Name.contains("@sha256:") }.reduce(0) { $0 + $1.Size * 1_000_000_000 }
    }

    /// Deletes all downloaded images. The VMs keep their disks. The next new VM downloads its image again.
    public func deleteImageCache() async throws {
        try check(await runner.run(Self.tool, ["prune", "--entries", "caches", "--space-budget", "0"]), ["prune"])
    }
}
