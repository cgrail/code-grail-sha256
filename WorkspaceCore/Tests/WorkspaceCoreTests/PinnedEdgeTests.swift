import XCTest
@testable import WorkspaceCore

final class PinnedEdgeTests: XCTestCase {
    private let list = CGRect(x: 0, y: 100, width: 300, height: 500)

    private func row(_ y: CGFloat) -> CGRect { CGRect(x: 0, y: y, width: 300, height: 60) }

    func testPinsAtTheEdgeThatTheRowScrolledPast() {
        XCTAssertEqual(PinnedEdge.of(row: row(40), in: list), .top)
        XCTAssertEqual(PinnedEdge.of(row: row(600), in: list), .bottom)
        XCTAssertNil(PinnedEdge.of(row: row(300), in: list))
        XCTAssertNil(PinnedEdge.of(row: row(60), in: list), "A part of the row shows")
        XCTAssertNil(PinnedEdge.of(row: row(40), in: .zero), "The list has no size yet")
    }

    func testAHiddenRowPinsAtTheNearerEdge() {
        XCTAssertEqual(PinnedEdge.afterHiding(row: row(120), in: list), .top)
        XCTAssertEqual(PinnedEdge.afterHiding(row: row(500), in: list), .bottom)
    }
}
