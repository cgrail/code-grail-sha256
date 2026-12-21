import XCTest
@testable import WorkspaceCore

final class ProjectMemoryTests: XCTestCase {
    func testAProjectCanGetMoreMemoryThanTheOthers() throws {
        var settings = try JSONDecoder().decode(AppSettings.self, from: Data(#"{"memoryGB": 4}"#.utf8))
        settings.setMemoryGB(6, projectPath: "/p")
        XCTAssertEqual(settings.containerSettings(projectPath: "/p").memoryGB, 6)
        XCTAssertEqual(settings.containerSettings(projectPath: "/other").memoryGB, 4)
        settings.setMemoryGB(100, projectPath: "/p")
        XCTAssertEqual(settings.memoryGB(projectPath: "/p"), 64)
        let loaded = try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(settings))
        XCTAssertEqual(loaded.memoryGB(projectPath: "/p"), 64)
    }

    func testMemoryIsNearlyFullFrom90Percent() {
        func stats(_ used: Int64, of limit: Int64) -> ContainerStats {
            ContainerStats(cpu: 0, memoryBytes: used, memoryLimitBytes: limit, receivedBytes: 0, sentBytes: 0)
        }
        XCTAssertTrue(stats(90, of: 100).memoryIsNearlyFull)
        XCTAssertFalse(stats(89, of: 100).memoryIsNearlyFull)
        XCTAssertFalse(stats(0, of: 0).memoryIsNearlyFull)
    }
}
