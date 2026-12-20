import XCTest
@testable import WorkspaceCore

final class DiscardChangesTests: XCTestCase {
    private func git(_ command: String...) -> [String] {
        ["git"] + HostGit.arguments(in: "/ws/p", command)
    }

    func testDiscardRestoresAChangedFileAndCleansANewFile() async throws {
        let runner = FakeRunner()
        let changes = WorkingChanges(runner: runner)

        try await changes.discard(ChangedFile(status: "R", path: "new.md", oldPath: "old.md"), in: "/ws/p")
        try await changes.discard(ChangedFile(status: "?", path: "a*.txt", oldPath: nil), in: "/ws/p")

        XCTAssertEqual(runner.calls, [
            git("--literal-pathspecs", "restore", "--source=HEAD", "--staged", "--worktree", "--", "old.md", "new.md"),
            git("--literal-pathspecs", "clean", "--force", "--", "a*.txt"),
        ])
    }

    func testDiscardAllResetsAndCleansTheWorktree() async throws {
        let runner = FakeRunner()

        try await WorkingChanges(runner: runner).discardAll(in: "/ws/p")

        XCTAssertEqual(runner.calls, [git("reset", "--hard", "HEAD"), git("clean", "--force", "-d")])
    }

    func testIgnoreLineEscapesPatterns() {
        XCTAssertEqual(WorkingChanges.ignoreLine(for: "dir/.DS_Store", allWithName: true), ".DS_Store")
        XCTAssertEqual(WorkingChanges.ignoreLine(for: "dir/a*.log", allWithName: false), "/dir/a\\*.log")
        XCTAssertEqual(WorkingChanges.ignoreLine(for: "#notes!", allWithName: false), "/\\#notes\\!")
        XCTAssertEqual(WorkingChanges.ignoreLine(for: "name ", allWithName: true), "name\\ ")
    }

    func testAddToGitignoreAppendsALine() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).path
        try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        let file = folder + "/.gitignore"

        try WorkingChanges.addToGitignore(".DS_Store", in: folder)
        XCTAssertEqual(try String(contentsOfFile: file, encoding: .utf8), ".DS_Store\n")

        try Data("build\u{e9}".utf8).write(to: URL(fileURLWithPath: file))
        try WorkingChanges.addToGitignore("/x", in: folder)
        XCTAssertEqual(try String(contentsOfFile: file, encoding: .utf8), "build\u{e9}\n/x\n")
    }

    func testAddToGitignoreRefusesALink() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).path
        try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        try "keep\n".write(toFile: folder + "/outside", atomically: true, encoding: .utf8)
        try FileManager.default.createSymbolicLink(atPath: folder + "/.gitignore", withDestinationPath: folder + "/outside")

        XCTAssertThrowsError(try WorkingChanges.addToGitignore("x", in: folder)) {
            XCTAssertEqual($0 as? WorkingChanges.IgnoreError, .notAFile(folder + "/.gitignore"))
            XCTAssertNotNil(($0 as? LocalizedError)?.errorDescription)
        }
        XCTAssertEqual(try String(contentsOfFile: folder + "/outside", encoding: .utf8), "keep\n")
    }
}

final class SuggestedIgnoresTests: XCTestCase {
    func testSuggestsCommonFilesAndFoldersAmongNewFiles() {
        let files = [
            ChangedFile(status: "?", path: "web/node_modules/react/index.js", oldPath: nil),
            ChangedFile(status: "?", path: "docs/.DS_Store", oldPath: nil),
            ChangedFile(status: "?", path: "notes/build", oldPath: nil),
            ChangedFile(status: "M", path: "dist/app.js", oldPath: nil),
            ChangedFile(status: "?", path: "src/main.swift", oldPath: nil),
        ]
        XCTAssertEqual(WorkingChanges.suggestedIgnores(in: files), [".DS_Store", "node_modules/", "build"])
        XCTAssertEqual(WorkingChanges.suggestedIgnores(in: []), [])
    }
}
