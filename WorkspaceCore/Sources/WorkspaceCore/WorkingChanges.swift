import Foundation

/// The changes in a worktree that are not committed: staged, not staged and new files.
/// Git runs on the Mac with the safe options of `HostGit`, so the hooks of the project do not run.
public struct WorkingChanges: Sendable {
    /// The id of the row of these changes in the history. Commit ids are hex, so no commit has it.
    public static let id = "changes"
    /// The most characters of the prompt to Claude. A long argument can fail to start the process.
    static let promptLimit = 60_000
    /// No tools and no MCP servers: the diff comes from the container and can hold instructions.
    static let claudeScript = AskClaude.findClaude
        + #"; exec claude -p --tools "" --strict-mcp-config --no-session-persistence "$1""#

    let runner: CommandRunner

    /// The number of changed files for the sidebar and **Git**: `nil` without changes, "99+" above 99, so that it stays narrow.
    public static func badge(count: Int?) -> String? {
        guard let count, count > 0 else { return nil }
        return count > 99 ? "99+" : String(count)
    }

    /// The title of the commit button, for example "Commit and Push 3 Files".
    public static func commitTitle(count: Int, pushes: Bool) -> String {
        (pushes ? "Commit and Push " : "Commit ") + (count == 1 ? "1 File" : "\(count) Files")
    }

    /// The title of the button that asks Claude for the message and commits with it.
    public static func claudeCommitTitle(pushes: Bool) -> String {
        pushes ? "Write with Claude, Commit and Push" : "Write with Claude and Commit"
    }

    public init(runner: CommandRunner) {
        self.runner = runner
    }

    /// The files that differ from the last commit, and the new files that git does not ignore, with the status `?`.
    // shortcut: needs a first commit, because it compares with HEAD. Handle an empty project if people ask.
    public func files(in path: String) async throws -> [ChangedFile] {
        let tracked = try await git(path, ["diff", "HEAD"] + GitHistory.plainDiffOptions + ["--name-status", "-z"])
        return GitDiff.parseChangedFiles(tracked) + (try await newFiles(in: path))
            .map { ChangedFile(status: "?", path: $0, oldPath: nil) }
    }

    /// The lines that the changes add and remove, against the last commit. All lines of a new file count as added.
    public func lineCounts(in path: String) async throws -> LineCounts {
        var counts = Self.parseShortStat(try await git(path, ["diff", "HEAD"] + GitHistory.plainDiffOptions + ["--shortstat"]))
        counts.added += Self.lineCount(ofNewFiles: try await newFiles(in: path), in: path)
        return counts
    }

    /// The largest new file that counts. A larger file is most likely data, not code.
    static let countLimit = 8_000_000

    /// Counts lines like git: a binary file has none, and a last line without a line break counts.
    /// Swift reads the files, because one git process for each new file is slow.
    static func lineCount(ofNewFiles files: [String], in path: String) -> Int {
        files.reduce(0) { sum, file in
            let full = (path as NSString).appendingPathComponent(file)
            // Only regular files: the container can make a link to a file outside the worktree, or a pipe that never ends.
            guard let attributes = try? FileManager.default.attributesOfItem(atPath: full),
                  attributes[.type] as? FileAttributeType == .typeRegular,
                  (attributes[.size] as? Int ?? .max) <= countLimit,
                  let data = FileManager.default.contents(atPath: full), !data.isEmpty,
                  !data.prefix(8000).contains(0) else { return sum }
            return sum + data.lazy.filter { $0 == 10 }.count + (data.last == 10 ? 0 : 1)
        }
    }

    /// Reads " 2 files changed, 10 insertions(+), 1 deletion(-)". Git leaves out a part that is 0.
    static func parseShortStat(_ text: String) -> LineCounts {
        LineCounts(added: text.firstMatch(of: #/(\d+) insertion/#).flatMap { Int($0.1) } ?? 0,
                   removed: text.firstMatch(of: #/(\d+) deletion/#).flatMap { Int($0.1) } ?? 0)
    }

    /// The diff of `file` against the last commit. A new file shows all its lines as added.
    /// With `ignoresWhitespace`, lines that differ only in spaces count as equal.
    public func diff(of file: ChangedFile, in path: String, ignoresWhitespace: Bool = false) async throws -> [DiffLine] {
        let options = GitHistory.plainDiffOptions + GitHistory.whitespaceOptions(ignoring: ignoresWhitespace)
        guard file.status == "?" else {
            return GitDiff.parse(try await git(path, ["diff", "HEAD"] + options
                + ["--"] + [file.oldPath, file.path].compactMap { $0 }))
        }
        let arguments = HostGit.arguments(in: path, ["diff", "--no-index"] + options
            + ["--", "/dev/null", file.path])
        let result = try await runner.run("git", arguments)
        // With --no-index, git ends with 1 when the files differ.
        guard result.status <= 1 else { throw CommandError(command: "git diff --no-index", result: result) }
        return GitDiff.parse(result.output)
    }

    /// Stages all changes and new files, and commits them with `message`.
    /// With an `identity`, the commit has the same author as the commits in the container.
    public func commit(message: String, identity: GitIdentity?, in path: String) async throws {
        _ = try await git(path, ["add", "--all"])
        let author = identity.map { ["-c", "user.name=" + $0.name, "-c", "user.email=" + $0.email] } ?? []
        _ = try await git(path, author + ["commit", "--quiet", "--message", message])
    }

    /// Asks Claude Code on the Mac for a commit message for the changes.
    public func suggestMessage(in path: String) async throws -> String {
        let diff = try await git(path, ["diff", "HEAD"] + GitHistory.plainDiffOptions)
        let prompt = Self.prompt(diff: diff, newFiles: try await newFiles(in: path))
        let result = try await runner.runChecked("sh", ["-c", Self.claudeScript, "sh", prompt])
        return result.output.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func prompt(diff: String, newFiles: [String]) -> String {
        var lines = [
            "Write a git commit message for the changes below. Answer with the message only, without quotes or a code block.",
            "The first line is an imperative subject of about 60 characters, without a prefix like \"feat:\".",
            "Add a body after an empty line only when the reason for the change is not clear from the diff.",
        ]
        if !newFiles.isEmpty {
            lines.append("\nNew files:\n" + newFiles.joined(separator: "\n"))
        }
        lines.append("\nDiff:\n" + diff)
        return String(lines.joined(separator: "\n").prefix(promptLimit))
    }

    private func newFiles(in path: String) async throws -> [String] {
        try await git(path, ["ls-files", "--others", "--exclude-standard", "-z"])
            .split(separator: "\0").map(String.init)
    }

    func git(_ path: String, _ command: [String]) async throws -> String {
        try await runner.runChecked("git", HostGit.arguments(in: path, command)).output
    }
}

/// The number of lines that changes add and remove.
public struct LineCounts: Equatable, Sendable {
    public var added: Int
    public var removed: Int
}
