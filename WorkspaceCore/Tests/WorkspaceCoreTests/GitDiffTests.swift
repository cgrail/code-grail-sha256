import XCTest
@testable import WorkspaceCore

final class GitDiffTests: XCTestCase {
    func testNamesTheStatusOfAChangedFile() {
        let names = ["M", "A", "?", "D", "R", "C", "U", "T"].map { ChangedFile(status: $0, path: "a", oldPath: nil).statusName }
        XCTAssertEqual(names, ["Modified", "Added", "Untracked", "Deleted", "Renamed", "Copied", "Conflict", "Changed"])
    }

    func testReadsChangedFilesWithRenames() async throws {
        let runner = FakeRunner()
        runner.on(["git"], output: ["M", "a.swift", "R100", "old.md", "new.md", "A", "dir/b c.txt", ""].joined(separator: "\0"))

        let files = try await GitHistory(runner: runner).changedFiles(of: "abc", in: "/ws/p")

        XCTAssertEqual(files, [
            ChangedFile(status: "M", path: "a.swift", oldPath: nil),
            ChangedFile(status: "R", path: "new.md", oldPath: "old.md"),
            ChangedFile(status: "A", path: "dir/b c.txt", oldPath: nil),
        ])
        XCTAssertTrue(runner.calls[0].contains("--no-ext-diff"))
        XCTAssertTrue(runner.calls[0].contains("--no-textconv"))
    }

    func testDiffPassesBothPathsOfARename() async throws {
        let runner = FakeRunner()
        _ = try await GitHistory(runner: runner).diff(of: "abc", file: ChangedFile(status: "R", path: "new.md", oldPath: "old.md"), in: "/ws/p")
        XCTAssertEqual(Array(runner.calls[0].suffix(4)), ["abc", "--", "old.md", "new.md"])
    }

    func testDiffsCanIgnoreWhitespace() async throws {
        let runner = FakeRunner()
        let file = ChangedFile(status: "M", path: "a.swift", oldPath: nil)
        _ = try await GitHistory(runner: runner).diff(of: "abc", file: file, in: "/ws/p", ignoresWhitespace: true)
        _ = try await WorkingChanges(runner: runner).diff(of: file, in: "/ws/p", ignoresWhitespace: true)
        _ = try await GitHistory(runner: runner).diff(of: "abc", file: file, in: "/ws/p")

        XCTAssertEqual(runner.calls.map { $0.contains("--ignore-all-space") }, [true, true, false])
    }

    func testParsesHunksWithLineNumbers() {
        let output = """
        diff --git a/f b/f
        index 1..2 100644
        --- a/f
        +++ b/f
        @@ -4,3 +4,3 @@ func main
         keep
        -old
        +new
        \\ No newline at end of file
        """

        XCTAssertEqual(GitDiff.parse(output), [
            DiffLine(kind: .hunk, text: "@@ -4,3 +4,3 @@ func main", oldNumber: nil, newNumber: nil),
            DiffLine(kind: .context, text: "keep", oldNumber: 4, newNumber: 4),
            DiffLine(kind: .removed, text: "old", oldNumber: 5, newNumber: nil),
            DiffLine(kind: .added, text: "new", oldNumber: nil, newNumber: 5),
        ])
    }

    func testBinaryDiffHasNoLines() {
        XCTAssertEqual(GitDiff.parse("diff --git a/i.png b/i.png\nBinary files a/i.png and b/i.png differ\n"), [])
    }

    func testSplitPairsRemovedWithAddedLines() {
        let hunk = DiffLine(kind: .hunk, text: "@@", oldNumber: nil, newNumber: nil)
        let keep = DiffLine(kind: .context, text: "keep", oldNumber: 1, newNumber: 1)
        let r1 = DiffLine(kind: .removed, text: "r1", oldNumber: 2, newNumber: nil)
        let r2 = DiffLine(kind: .removed, text: "r2", oldNumber: 3, newNumber: nil)
        let a1 = DiffLine(kind: .added, text: "a1", oldNumber: nil, newNumber: 2)
        let a2 = DiffLine(kind: .added, text: "a2", oldNumber: nil, newNumber: 3)

        XCTAssertEqual(GitDiff.splitRows([hunk, keep, r1, r2, a1, keep, a2, r1]), [
            SplitRow(left: hunk, right: hunk),
            SplitRow(left: keep, right: keep),
            SplitRow(left: r1, right: a1),
            SplitRow(left: r2, right: nil),
            SplitRow(left: keep, right: keep),
            SplitRow(left: nil, right: a2),
            SplitRow(left: r1, right: nil),
        ])
    }
}
