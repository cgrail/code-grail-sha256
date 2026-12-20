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
}
