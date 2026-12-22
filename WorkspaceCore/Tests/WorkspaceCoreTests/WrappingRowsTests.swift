import XCTest
@testable import WorkspaceCore

final class WrappingRowsTests: XCTestCase {
    func testAViewThatDoesNotFitStartsANewRow() {
        let sizes = [(40, 10), (52, 20), (30, 10), (100, 10), (10, 10)].map { CGSize(width: $0.0, height: $0.1) }
        let origins = WrappingRows.frames(sizes: sizes, width: 100, spacing: 8).map(\.origin)
        XCTAssertEqual(origins, [CGPoint(x: 0, y: 0), CGPoint(x: 48, y: 0), CGPoint(x: 0, y: 28),
                                 CGPoint(x: 0, y: 46), CGPoint(x: 0, y: 64)])
    }
}
