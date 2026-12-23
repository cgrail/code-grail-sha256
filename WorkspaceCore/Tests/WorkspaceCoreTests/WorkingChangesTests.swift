import XCTest
@testable import WorkspaceCore

final class WorkingChangesTests: XCTestCase {
    private func git(_ command: String...) -> [String] {
        ["git"] + HostGit.arguments(in: "/ws/p", command)
    }

    func testTheCommitButtonTellsIfItPushes() {
        XCTAssertEqual(WorkingChanges.commitTitle(count: 1, pushes: false), "Commit 1 File")
        XCTAssertEqual(WorkingChanges.commitTitle(count: 3, pushes: true), "Commit and Push 3 Files")
        XCTAssertEqual(WorkingChanges.claudeCommitTitle(pushes: true), "Write with Claude, Commit and Push")
        XCTAssertEqual(WorkingChanges.claudeCommitTitle(pushes: false), "Write with Claude and Commit")
    }

    func testListsChangedAndNewFiles() async throws {
        let runner = FakeRunner()
        runner.on(git("diff"), output: ["M", "a.swift", ""].joined(separator: "\0"))
        runner.on(git("ls-files"), output: ["new.txt", "dir/b c.md", ""].joined(separator: "\0"))

        let files = try await WorkingChanges(runner: runner).files(in: "/ws/p")

        XCTAssertEqual(files, [
            ChangedFile(status: "M", path: "a.swift", oldPath: nil),
            ChangedFile(status: "?", path: "new.txt", oldPath: nil),
            ChangedFile(status: "?", path: "dir/b c.md", oldPath: nil),
        ])
        XCTAssertTrue(runner.calls[0].contains("--no-ext-diff"))
        XCTAssertEqual(runner.calls[1].suffix(3), ["--others", "--exclude-standard", "-z"])
    }

    func testCountsAddedAndRemovedLines() async throws {
        let runner = FakeRunner()
        runner.on(git("diff"), output: " 2 files changed, 10 insertions(+), 1 deletion(-)\n")

        let counts = try await WorkingChanges(runner: runner).lineCounts(in: "/ws/p")

        XCTAssertEqual(counts, LineCounts(added: 10, removed: 1))
        XCTAssertEqual(runner.calls[0].last, "--shortstat")
        XCTAssertEqual(WorkingChanges.parseShortStat(" 1 file changed, 3 deletions(-)\n"), LineCounts(added: 0, removed: 3))
        XCTAssertEqual(WorkingChanges.parseShortStat(""), LineCounts(added: 0, removed: 0))
    }

    func testCountsTheLinesOfNewTextFilesOnly() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).path
        try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        let write = { (name: String, text: String) in
            _ = FileManager.default.createFile(atPath: folder + "/" + name, contents: Data(text.utf8))
        }
        write("a.txt", "one\ntwo\n")
        write("b.txt", "one\ntwo")
        write("empty.txt", "")
        write("binary", "a\0b\n")
        try FileManager.default.createSymbolicLink(atPath: folder + "/link", withDestinationPath: folder + "/a.txt")
        let runner = FakeRunner()
        runner.on(["git"] + HostGit.arguments(in: folder, ["diff"]), output: " 1 file changed, 1 insertion(+)\n")
        runner.on(["git"] + HostGit.arguments(in: folder, ["ls-files"]),
                  output: ["a.txt", "b.txt", "empty.txt", "binary", "link", "gone.txt", ""].joined(separator: "\0"))

        let counts = try await WorkingChanges(runner: runner).lineCounts(in: folder)

        XCTAssertEqual(counts, LineCounts(added: 5, removed: 0))
    }

    func testDiffOfANewFileComparesWithNothing() async throws {
        let runner = FakeRunner()
        runner.on(git("diff"), status: 1, output: "@@ -0,0 +1 @@\n+hello\n")

        let lines = try await WorkingChanges(runner: runner).diff(of: ChangedFile(status: "?", path: "new.txt", oldPath: nil), in: "/ws/p")

        XCTAssertEqual(lines.last, DiffLine(kind: .added, text: "hello", oldNumber: nil, newNumber: 1))
        XCTAssertEqual(runner.calls[0].suffix(3), ["--", "/dev/null", "new.txt"])
        XCTAssertTrue(runner.calls[0].contains("--no-index"))
    }

    func testDiffOfANewFileFailsOnAnError() async {
        let runner = FakeRunner()
        runner.on(git("diff"), status: 2, errorOutput: "fatal")

        do {
            _ = try await WorkingChanges(runner: runner).diff(of: ChangedFile(status: "?", path: "x", oldPath: nil), in: "/ws/p")
            XCTFail("expected an error")
        } catch {}
    }

    func testDiffOfAChangedFileComparesWithTheLastCommit() async throws {
        let runner = FakeRunner()
        _ = try await WorkingChanges(runner: runner).diff(of: ChangedFile(status: "R", path: "new.md", oldPath: "old.md"), in: "/ws/p")
        XCTAssertEqual(Array(runner.calls[0].prefix(9)), git("diff", "HEAD"))
        XCTAssertEqual(runner.calls[0].suffix(3), ["--", "old.md", "new.md"])
    }

    func testCommitStagesAllAndUsesTheIdentity() async throws {
        let runner = FakeRunner()

        try await WorkingChanges(runner: runner).commit(message: "Fix the bug",
            identity: GitIdentity(name: "Ann Lee", email: "ann@example.com"), in: "/ws/p")

        XCTAssertEqual(runner.calls, [
            git("add", "--all"),
            git("-c", "user.name=Ann Lee", "-c", "user.email=ann@example.com", "commit", "--quiet", "--message", "Fix the bug"),
        ])
    }

    func testSuggestsAMessageWithClaudeWithoutTools() async throws {
        let runner = FakeRunner()
        runner.on(git("diff"), output: "+print(1)\n")
        runner.on(git("ls-files"), output: "new.txt\0")
        runner.on(["sh"], output: "\nAdd a greeting\n")

        let message = try await WorkingChanges(runner: runner).suggestMessage(in: "/ws/p")

        XCTAssertEqual(message, "Add a greeting")
        let claude = try XCTUnwrap(runner.calls.last)
        XCTAssertTrue(claude[2].contains(#"--tools "" --strict-mcp-config"#))
        XCTAssertTrue(claude.last!.contains("New files:\nnew.txt"))
        XCTAssertTrue(claude.last!.hasSuffix("Diff:\n+print(1)\n"))
    }

    func testPromptStaysShort() {
        let prompt = WorkingChanges.prompt(diff: String(repeating: "x", count: 100_000), newFiles: [])
        XCTAssertEqual(prompt.count, WorkingChanges.promptLimit)
    }
}
