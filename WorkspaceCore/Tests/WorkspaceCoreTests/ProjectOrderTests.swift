import XCTest
@testable import WorkspaceCore

final class ProjectOrderTests: XCTestCase {
    private let projects = ["a", "b", "c"].map { WorkspaceScanner.project(name: $0, path: "/" + $0, entries: []) }
    /// Home, then each project with its main checkout, then a group.
    private let rows = [nil, "/a", nil, "/b", nil, "/c", nil, nil]

    private func order(from source: Int, to destination: Int) -> [String] {
        var settings = AppSettings.defaults
        settings.moveProject(rows: rows, from: source, to: destination, projects: projects)
        return settings.ordered(projects).map(\.name)
    }

    func testAMovedProjectGoesInFrontOfTheNextProject() {
        XCTAssertEqual(order(from: 5, to: 0), ["c", "a", "b"], "above Home")
        XCTAssertEqual(order(from: 5, to: 2), ["a", "c", "b"], "between the folders of a")
        XCTAssertEqual(order(from: 1, to: 5), ["b", "a", "c"])
        XCTAssertEqual(order(from: 1, to: 8), ["b", "c", "a"], "below the last row")
    }

    func testADropOnTheSamePlaceOrOfAnotherRowChangesNothing() {
        var settings = AppSettings.defaults
        settings.moveProject(rows: rows, from: 3, to: 3, projects: projects)
        settings.moveProject(rows: rows, from: 2, to: 6, projects: projects)
        XCTAssertEqual(settings.projectOrder, [])
    }

    func testANewProjectComesLastAndTheOrderIsSaved() throws {
        var settings = AppSettings.defaults
        settings.projectOrder = ["/other", "/c", "/a"]
        XCTAssertEqual(settings.ordered(projects).map(\.name), ["c", "a", "b"])
        settings.moveProject(rows: rows, from: 3, to: 0, projects: projects)
        XCTAssertEqual(settings.projectOrder, ["/b", "/a", "/c", "/other"])
        let decoded = try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(settings))
        XCTAssertEqual(decoded.projectOrder, settings.projectOrder)
        XCTAssertEqual(try JSONDecoder().decode(AppSettings.self, from: Data("{}".utf8)).projectOrder, [])
    }
}
