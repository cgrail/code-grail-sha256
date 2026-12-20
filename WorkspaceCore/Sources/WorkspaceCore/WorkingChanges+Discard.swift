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

    /// Puts all files of the worktree `path` back to the last commit, and deletes the new files and folders
    /// that git does not know. The files that git ignores stay.
    public func discardAll(in path: String) async throws {
        _ = try await git(path, ["reset", "--hard", "HEAD"])
        _ = try await git(path, ["clean", "--force", "-d"])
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

extension WorkingChanges {
    /// Files and folders that most projects do not commit: system files, dependencies and build output.
    static let commonIgnores = [".DS_Store", "Thumbs.db", "node_modules", "target", "dist", "build", ".build",
                                "DerivedData", "__pycache__", ".venv"]

    /// The `.gitignore` lines for the common files and folders among the new files, in the order of `commonIgnores`.
    /// A folder gets a `/` at the end, so that the line does not match a file with the same name.
    public static func suggestedIgnores(in files: [ChangedFile]) -> [String] {
        var folders = Set<String>()
        var names = Set<String>()
        for file in files where file.status == "?" {
            let parts = file.path.split(separator: "/").map(String.init)
            folders.formUnion(parts.dropLast())
            if let last = parts.last { names.insert(last) }
        }
        return commonIgnores.compactMap { name in
            folders.contains(name) ? name + "/" : names.contains(name) ? name : nil
        }
    }
}
