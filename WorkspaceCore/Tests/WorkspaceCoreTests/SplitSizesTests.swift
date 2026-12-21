import XCTest
@testable import WorkspaceCore

final class SplitSizesTests: XCTestCase {
    func testStartsEqual() {
        XCTAssertEqual(SplitSizes.equal(2), [0.5, 0.5])
        XCTAssertEqual(SplitSizes.equal(4), [0.25, 0.25, 0.25, 0.25])
    }

    func testMovingADividerChangesOnlyItsTwoPanes() {
        let sizes = SplitSizes.moving([0.25, 0.25, 0.5], divider: 1, by: 0.25, minimum: 0.1)

        XCTAssertEqual(sizes[0], 0.25, accuracy: 1e-9)
        XCTAssertEqual(sizes[1], 0.5, accuracy: 1e-9)
        XCTAssertEqual(sizes[2], 0.25, accuracy: 1e-9)
    }

    func testPanesKeepTheMinimum() {
        XCTAssertEqual(SplitSizes.moving([0.5, 0.5], divider: 0, by: -0.9, minimum: 0.1)[0], 0.1, accuracy: 1e-9)
        XCTAssertEqual(SplitSizes.moving([0.5, 0.5], divider: 0, by: 0.9, minimum: 0.1)[1], 0.1, accuracy: 1e-9)
        XCTAssertEqual(SplitSizes.moving([0.1, 0.1, 0.8], divider: 0, by: 0.05, minimum: 0.2), [0.1, 0.1, 0.8])
        XCTAssertEqual(SplitSizes.moving([0.5, 0.5], divider: 1, by: 0.1, minimum: 0.1), [0.5, 0.5])
    }

    func testADraggedPaneKeepsItsLengthInsideTheWindow() {
        XCTAssertEqual(SplitSizes.length(dragged: 0, standard: 300, minimum: 200, maximum: 600), 300)
        XCTAssertEqual(SplitSizes.length(dragged: 500, standard: 300, minimum: 200, maximum: 600), 500)
        XCTAssertEqual(SplitSizes.length(dragged: 900, standard: 300, minimum: 200, maximum: 600), 600)
        XCTAssertEqual(SplitSizes.length(dragged: 50, standard: 300, minimum: 200, maximum: 600), 200)
        XCTAssertEqual(SplitSizes.length(dragged: 500, standard: 300, minimum: 200, maximum: -40), 200)
    }
}
