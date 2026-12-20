import XCTest
@testable import WorkspaceCore

final class ListSelectionTests: XCTestCase {
    func testMovesAndStopsAtTheEnds() {
        let ids = ["a", "b", "c"]
        XCTAssertEqual(ListSelection.move(from: "b", by: 1, in: ids), "c")
        XCTAssertEqual(ListSelection.move(from: "b", by: -1, in: ids), "a")
        XCTAssertEqual(ListSelection.move(from: "c", by: 1, in: ids), "c")
        XCTAssertEqual(ListSelection.move(from: "a", by: -1, in: ids), "a")
        XCTAssertEqual(ListSelection.move(from: "changes", by: 1, in: ids), "a")
        XCTAssertNil(ListSelection.move(from: "a", by: 1, in: []))
    }

    func testMovesUpToTheItemAboveTheList() {
        let ids = ["a", "b"]
        XCTAssertEqual(ListSelection.move(from: "a", by: -1, in: ids, above: "changes"), "changes")
        XCTAssertEqual(ListSelection.move(from: "changes", by: -1, in: ids, above: "changes"), "changes")
        XCTAssertEqual(ListSelection.move(from: "changes", by: 1, in: ids, above: "changes"), "a")
        XCTAssertEqual(ListSelection.move(from: "gone", by: 1, in: ids, above: "changes"), "a")
    }
}
