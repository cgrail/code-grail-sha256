import XCTest
@testable import WorkspaceCore

final class ProjectAutoStartTests: XCTestCase {
    func testAContainerStartsAutomaticallyAndAVMOnlyWhenTheProjectSaysSo() throws {
        let worktree = Sample.worktree("a", project: "app")
        var settings = try JSONDecoder().decode(AppSettings.self, from: Data("{}".utf8))
        XCTAssertTrue(settings.startsAutomatically(worktree))
        settings.setRuntime(.vm, projectPath: worktree.projectPath)
        XCTAssertFalse(settings.startsAutomatically(worktree), "a VM is off by default")
        settings.setStartsAutomatically(true, projectPath: worktree.projectPath, runtime: .vm)
        XCTAssertTrue(settings.startsAutomatically(worktree))
        settings.setStartsAutomatically(false, projectPath: worktree.projectPath, runtime: .container)
        settings.setStartsAutomatically(false, projectPath: worktree.projectPath, runtime: .mac)
        XCTAssertTrue(settings.startsAutomatically(worktree), "the switch of the container does not change the VM")
        settings.setRuntime(.container, projectPath: worktree.projectPath)
        XCTAssertFalse(settings.startsAutomatically(worktree))
        settings.setRuntime(.mac, for: worktree)
        XCTAssertTrue(settings.startsAutomatically(worktree), "a folder on the Mac always starts")
        let loaded = try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(settings))
        XCTAssertEqual(loaded.projectsWithoutAutoStart, [worktree.projectPath])
        XCTAssertEqual(loaded.projectsWithVMAutoStart, [worktree.projectPath])
    }
}
