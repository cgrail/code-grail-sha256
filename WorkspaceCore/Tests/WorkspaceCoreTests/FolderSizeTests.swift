import XCTest
@testable import WorkspaceCore

final class FolderSizeTests: XCTestCase {
    private var root: URL!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("folder-size-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try FileManager.default.removeItem(at: root)
    }

    private func write(_ path: String, kilobytes: Int) throws {
        let url = root.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data((0..<kilobytes * 1024).map { _ in UInt8.random(in: 0...255) }).write(to: url)
    }

    func testAddsTheFilesOfEachFolderAndSortsBySize() async throws {
        try write("readme.md", kilobytes: 4)
        try write("node_modules/a/index.js", kilobytes: 64)
        try write("node_modules/b.js", kilobytes: 32)

        let scanned = await FolderSize.scan(path: root.path)

        let size = try XCTUnwrap(scanned)
        XCTAssertEqual(size.name, root.lastPathComponent)
        XCTAssertEqual(size.children.map(\.name), ["node_modules", "readme.md"])
        XCTAssertEqual(size.children.map(\.isFolder), [true, false])
        XCTAssertEqual(size.folder(at: ["node_modules"])?.bytes, 96 * 1024)
        XCTAssertEqual(size.folder(at: ["node_modules", "a"])?.children.map(\.name), ["index.js"])
        XCTAssertEqual(size.bytes, 100 * 1024)
        XCTAssertNil(size.folder(at: ["readme.md"]))
    }

    func testCountsAHardLinkOnceAndDoesNotFollowLinks() async throws {
        try write("a/file", kilobytes: 32)
        try FileManager.default.linkItem(at: root.appendingPathComponent("a/file"), to: root.appendingPathComponent("a/same"))
        try FileManager.default.createSymbolicLink(at: root.appendingPathComponent("loop"), withDestinationURL: root)

        let size = await FolderSize.scan(path: root.path)

        XCTAssertEqual(size?.bytes, 32 * 1024)
        XCTAssertEqual(size?.children.map(\.name), ["a", "loop"])
    }

    func testKeepsAFolderThatItCannotRead() async throws {
        try write("closed/file", kilobytes: 4)
        try write("open/file", kilobytes: 4)
        let closed = root.appendingPathComponent("closed").path
        try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: closed)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: closed) }

        let size = await FolderSize.scan(path: root.path)

        XCTAssertEqual(size?.children.map(\.name), ["open", "closed"])
        XCTAssertEqual(size?.folder(at: ["closed"])?.children, [])
    }

    func testGivesNothingForAMissingFolderAFileOrACancelledTask() async throws {
        try write("file", kilobytes: 4)
        let path = root.path
        let missing = await FolderSize.scan(path: path + "/missing")
        let file = await FolderSize.scan(path: path + "/file")
        let cancelled = await Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return await FolderSize.scan(path: path)
        }.value

        XCTAssertNil(missing)
        XCTAssertNil(file)
        XCTAssertNil(cancelled)
    }
}
