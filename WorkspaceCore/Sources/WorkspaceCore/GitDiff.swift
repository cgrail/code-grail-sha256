import Foundation

/// A file that a commit changed.
public struct ChangedFile: Codable, Hashable, Identifiable, Sendable {
    /// The first letter of the git status, for example `M` for modified or `R` for renamed.
    public let status: String
    public let path: String
    /// The path before a rename or copy.
    public let oldPath: String?

    public var id: String { path }

    /// The status as a word, for example "Modified" for `M` or "Untracked" for a new file that git does not know.
    public var statusName: String {
        switch status {
        case "A": "Added"
        case "C": "Copied"
        case "D": "Deleted"
        case "M": "Modified"
        case "R": "Renamed"
        case "U": "Conflict"
        case "?": "Untracked"
        default: "Changed"
        }
    }
}

/// One line of a diff.
public struct DiffLine: Equatable, Sendable {
    public enum Kind: Sendable { case hunk, context, added, removed }
    public let kind: Kind
    public let text: String
    public let oldNumber: Int?
    public let newNumber: Int?
}

/// One row of a side-by-side diff: the old line on the left, the new line on the right.
public struct SplitRow: Equatable, Sendable {
    public let left: DiffLine?
    public let right: DiffLine?
}

extension GitHistory {
    /// Options for diffs. The containers can write the `.git` folder of a project, so external diff
    /// and text conversion programs from its config must not run on the Mac.
    static let plainDiffOptions = ["--no-color", "--no-ext-diff", "--no-textconv", "-M"]
    static let diffOptions = ["--format=", "--diff-merges=first-parent"] + plainDiffOptions

    static func whitespaceOptions(ignoring: Bool) -> [String] { ignoring ? ["--ignore-all-space"] : [] }

    /// The files that `hash` changed. For a merge, the changes against its first parent.
    public func changedFiles(of hash: String, in path: String) async throws -> [ChangedFile] {
        let result = try await runner.runChecked("git", HostGit.arguments(in: path,
            ["show"] + Self.diffOptions + ["--name-status", "-z", hash]))
        return GitDiff.parseChangedFiles(result.output)
    }

    /// The diff of `file` in `hash`. With `ignoresWhitespace`, lines that differ only in spaces count as equal.
    public func diff(of hash: String, file: ChangedFile, in path: String, ignoresWhitespace: Bool = false) async throws -> [DiffLine] {
        let result = try await runner.runChecked("git", HostGit.arguments(in: path,
            ["show"] + Self.diffOptions + Self.whitespaceOptions(ignoring: ignoresWhitespace) + [hash, "--"] + [file.oldPath, file.path].compactMap { $0 }))
        return GitDiff.parse(result.output)
    }
}

public enum GitDiff {
    /// Parses `--name-status -z`: a status, then one path, or two for a rename or copy.
    static func parseChangedFiles(_ output: String) -> [ChangedFile] {
        var fields = output.components(separatedBy: "\0").filter { !$0.isEmpty }[...]
        var files: [ChangedFile] = []
        while let status = fields.popFirst().map({ String($0.prefix(1)) }) {
            let hasOldPath = status == "R" || status == "C"
            let oldPath = hasOldPath ? fields.popFirst() : nil
            guard let path = fields.popFirst() else { break }
            files.append(ChangedFile(status: status, path: path, oldPath: oldPath))
        }
        return files
    }

    /// The lines of the hunks in a unified diff. A binary file has none.
    public static func parse(_ output: String) -> [DiffLine] {
        var lines: [DiffLine] = []
        var old = 0, new = 0, inHunk = false
        for line in output.split(separator: "\n", omittingEmptySubsequences: false).map(String.init) {
            if line.hasPrefix("@@") {
                inHunk = true
                let ranges = line.split(separator: " ").dropFirst().prefix(2)
                    .map { Int($0.dropFirst().split(separator: ",").first ?? "") ?? 0 }
                old = ranges.first ?? 0
                new = ranges.last ?? 0
                lines.append(DiffLine(kind: .hunk, text: line, oldNumber: nil, newNumber: nil))
            } else if line.hasPrefix("diff ") {
                inHunk = false
            } else if inHunk, let marker = line.first {
                let text = String(line.dropFirst())
                switch marker {
                case "+":
                    lines.append(DiffLine(kind: .added, text: text, oldNumber: nil, newNumber: new)); new += 1
                case "-":
                    lines.append(DiffLine(kind: .removed, text: text, oldNumber: old, newNumber: nil)); old += 1
                case " ":
                    lines.append(DiffLine(kind: .context, text: text, oldNumber: old, newNumber: new)); old += 1; new += 1
                default:
                    break // "\ No newline at end of file"
                }
            }
        }
        return lines
    }

    /// Puts each run of removed lines next to the run of added lines that follows it.
    public static func splitRows(_ lines: [DiffLine]) -> [SplitRow] {
        var rows: [SplitRow] = []
        var removed: [DiffLine] = [], added: [DiffLine] = []
        func flush() {
            for index in 0..<max(removed.count, added.count) {
                rows.append(SplitRow(left: removed.indices.contains(index) ? removed[index] : nil,
                                     right: added.indices.contains(index) ? added[index] : nil))
            }
            removed = []; added = []
        }
        for line in lines {
            switch line.kind {
            case .removed:
                if !added.isEmpty { flush() }
                removed.append(line)
            case .added:
                added.append(line)
            case .hunk, .context:
                flush()
                rows.append(SplitRow(left: line, right: line))
            }
        }
        flush()
        return rows
    }
}
