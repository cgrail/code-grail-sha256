import Foundation

/// How often the user ran each command in the terminals of a folder. **Overview** and the terminal show the commands
/// that a folder uses most, as buttons. The app saves the counts in their own file.
public struct FolderCommands: Codable, Equatable, Sendable {
    /// How many commands the buttons show.
    public static let shownCount = 5
    /// How many commands each folder keeps. When a new command comes, the command with the lowest count goes.
    static let keptCount = 50
    /// Commands that only look at something, or that each folder uses. They get no button.
    static let skippedWords: Set<String> = ["cd", "ls", "ll", "la", "l", "pwd", "clear", "exit", "history", "echo",
                                            "cat", "less", "more", "man", "which", "type", "fg", "bg", "jobs"]
    static let skippedCommands: Set<String> = ["git status", "git diff", "git log", "git pull", "git push"]

    /// The count of each command, by folder path.
    public private(set) var counts: [String: [String: Int]] = [:]

    public init() {}

    /// Counts `command` for the folder in `path`.
    public mutating func record(_ command: String, path: String) {
        let command = command.trimmingCharacters(in: .whitespaces)
        guard let word = command.split(separator: " ").first, !Self.skippedWords.contains(String(word)),
              !Self.skippedCommands.contains(command) else { return }
        var folder = counts[path] ?? [:]
        if folder[command] == nil, folder.count >= Self.keptCount, let least = Self.ranked(folder).last {
            folder[least] = nil
        }
        folder[command, default: 0] += 1
        counts[path] = folder
    }

    /// The commands of the folder in `path` that ran most, the most first.
    public func top(path: String) -> [String] {
        Array(Self.ranked(counts[path] ?? [:]).prefix(Self.shownCount))
    }

    /// The most first. Commands with the same count are in alphabetical order, so the buttons keep their places.
    private static func ranked(_ folder: [String: Int]) -> [String] {
        folder.sorted { ($1.value, $0.key) < ($0.value, $1.key) }.map(\.key)
    }

    /// `~/Library/Application Support/CodeGrail/commands.json`.
    public static var standardURL: URL { AppFolders.applicationSupport.appendingPathComponent("commands.json") }

    /// Returns no counts when the file is missing or cannot be read.
    public static func load(from url: URL = standardURL) -> FolderCommands {
        (try? Data(contentsOf: url)).flatMap { try? JSONDecoder().decode(FolderCommands.self, from: $0) } ?? FolderCommands()
    }

    public func save(to url: URL = standardURL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(self).write(to: url, options: .atomic)
    }
}
