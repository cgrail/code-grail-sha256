import XCTest
@testable import WorkspaceCore

final class ProjectCloneTests: XCTestCase {
    private func clone() -> ProjectClone {
        ProjectClone(repository: GitHubRepository(name: "big", nameWithOwner: "me/big"), options: CloneOptions(memoryGB: 4),
                     rootPath: "/ws", logPath: "/tmp/log")
    }

    func testStatusIsTheProgressOfGit() {
        var clone = clone()
        XCTAssertEqual(clone.id, "clone:/ws/big")
        clone.log.append("Cloning into '/ws/big'...\n")
        XCTAssertEqual(clone.status, "Cloning…")
        clone.log.append("Receiving objects:   4% (40/1000)\rReceiving objects:  45% (450/1000), 12 MiB | 3 MiB/s")
        XCTAssertEqual(clone.status, "Receiving objects: 45%")
        clone.fail(GitHubProjectsError.notInstalled)
        XCTAssertEqual(clone.status, "Clone failed")
    }

    func testTheFolderOfACloneIsAProjectOnlyWhenItIsComplete() {
        func project(_ name: String) -> Project {
            let path = "/ws/" + name
            return Project(name: name, path: path, mainCheckout: EditorTarget(path: path, name: name, branch: "main",
                                                                              kind: .mainCheckout, projectPath: path), worktrees: [])
        }
        func names(_ clone: ProjectClone) -> [String] {
            ProjectClone.complete([project("big"), project("other")], clones: [clone]).map(\.name)
        }
        var clone = clone()
        XCTAssertEqual(names(clone), ["other"])
        clone.fail(GitHubProjectsError.gitLFSMissing("/ws/big"))
        XCTAssertEqual(names(clone), ["other"])
        // The folder of another project was there before the clone.
        clone.fail(GitHubProjectsError.folderExists("/ws/big"))
        XCTAssertEqual(names(clone), ["big", "other"])
        clone.state = .finished
        XCTAssertEqual(names(clone), ["big", "other"])
    }
}
