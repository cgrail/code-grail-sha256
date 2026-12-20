import Foundation

/// Takes back the changes of one file, or tells git to ignore a new file.
extension WorkingChanges {
    public enum IgnoreError: Error, Equatable, LocalizedError {
        case notAFile(String)

        public var errorDescription: String? {
            switch self {
            case .notAFile(let path): "\(path) is not a file. The app changes only a file."
            }
        }
    }

    /// Puts `file` back to the last commit, also in the index. Git deletes a new file that it does not know.
    public func discard(_ file: ChangedFile, in path: String) async throws {
        // Literal paths: a file name with `*` must not select other files.
        if file.status == "?" {
            _ = try await git(path, ["--literal-pathspecs", "clean", "--force", "--", file.path])
        } else {
            _ = try await git(path, ["--literal-pathspecs", "restore", "--source=HEAD", "--staged", "--worktree", "--"]
                + [file.oldPath, file.path].compactMap { $0 })
        }
    }

    /// The `.gitignore` line for `file`: only this file, or with `allWithName` the files with its name in all folders.
    public static func ignoreLine(for file: String, allWithName: Bool) -> String {
        let pattern = allWithName ? (file as NSString).lastPathComponent : file
        var escaped = pattern.reduce(into: "") { text, char in
            if "\\*?[!#".contains(char) { text.append("\\") }
            text.append(char)
        }
        // Git drops spaces at the end of a line, except a space after a backslash.
        if escaped.hasSuffix(" ") { escaped.insert("\\", at: escaped.index(before: escaped.endIndex)) }
        return allWithName ? escaped : "/" + escaped
    }

    /// Adds `line` at the end of `.gitignore` in the worktree `path`. The other bytes of the file stay as they are.
    public static func addToGitignore(_ line: String, in path: String) throws {
        let file = (path as NSString).appendingPathComponent(".gitignore")
        var data = Data()
        if let attributes = try? FileManager.default.attributesOfItem(atPath: file) {
            // Only a regular file: the container can put a link there to a file outside the worktree.
            guard attributes[.type] as? FileAttributeType == .typeRegular else { throw IgnoreError.notAFile(file) }
            data = try Data(contentsOf: URL(fileURLWithPath: file))
        }
        if let last = data.last, last != 10 { data.append(10) }
        data.append(Data((line + "\n").utf8))
        try data.write(to: URL(fileURLWithPath: file))
    }
}
