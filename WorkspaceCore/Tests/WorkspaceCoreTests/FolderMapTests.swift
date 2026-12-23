import XCTest
@testable import WorkspaceCore

final class FolderMapTests: XCTestCase {
    private func file(_ name: String, _ bytes: Int64) -> FolderSize { FolderSize(name: name, bytes: bytes, isFolder: false) }

    func testTheAreaShowsTheSizeAndTheTilesDoNotOverlap() {
        let sizes: [Double] = [6, 6, 4, 3, 2, 2, 1]
        let area = CGRect(x: 10, y: 20, width: 600, height: 400)

        let rects = FolderMap.rects(for: sizes, in: area)

        XCTAssertEqual(rects.count, sizes.count)
        for (index, rect) in rects.enumerated() {
            XCTAssertEqual(rect.width * rect.height, sizes[index] * 10_000, accuracy: 0.01)
            XCTAssertTrue(area.insetBy(dx: -0.01, dy: -0.01).contains(rect))
            XCTAssertLessThan(max(rect.width / rect.height, rect.height / rect.width), 3)
            for other in rects[(index + 1)...] {
                let overlap = rect.intersection(other)
                XCTAssertTrue(overlap.isNull || overlap.width * overlap.height < 0.01)
            }
        }
    }

    func testLeavesOutWhatIsTooSmallToSee() {
        let area = CGRect(x: 0, y: 0, width: 100, height: 100)

        XCTAssertEqual(FolderMap.rects(for: [1_000_000, 1, 0], in: area).count, 1)
        XCTAssertEqual(FolderMap.rects(for: [0, 0], in: area), [])
        XCTAssertEqual(FolderMap.rects(for: [1], in: .zero), [])
    }

    func testTheContentOfAFolderIsBelowItsLabel() throws {
        let modules = FolderSize(name: "node_modules", bytes: 300, isFolder: true, children: [file("a.js", 200), file("b.js", 100)])
        let root = FolderSize(name: "app", bytes: 400, isFolder: true, children: [modules, file("readme.md", 100)])

        let tiles = FolderMap.tiles(of: root, in: CGSize(width: 400, height: 300))

        XCTAssertEqual(tiles.map(\.path), ["node_modules", "node_modules/a.js", "node_modules/b.js", "readme.md"])
        XCTAssertEqual(tiles.map(\.group), [0, 0, 0, 1])
        let top = FolderMap.tiles(of: root, in: CGSize(width: 400, height: 300), subfolders: false)
        XCTAssertEqual(top, [tiles[0], tiles[3]], "the same places, without the content")
        XCTAssertTrue(tiles[0].hasLabel)
        XCTAssertGreaterThanOrEqual(tiles[1].rect.minY, tiles[0].rect.minY + FolderMap.labelHeight)
        XCTAssertTrue(tiles[0].rect.contains(tiles[1].rect))
        XCTAssertEqual(FolderMap.tile(at: CGPoint(x: 5, y: 5), in: tiles)?.path, "node_modules")
        XCTAssertEqual(FolderMap.tile(at: CGPoint(x: tiles[1].rect.midX, y: tiles[1].rect.midY), in: tiles)?.path, "node_modules/a.js")
        XCTAssertNil(FolderMap.tile(at: CGPoint(x: 900, y: 5), in: tiles))
    }
}
