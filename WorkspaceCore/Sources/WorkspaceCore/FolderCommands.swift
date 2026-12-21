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

    /// Counts `line` for the folder in `path`. A line like `cd ui && npm start` counts as `npm start` in the subfolder `ui`.
    public mutating func record(_ line: String, path: String) {
        let parsed = FolderCommand(line: line.trimmingCharacters(in: .whitespaces))
        let command = parsed.command
        guard let word = command.split(separator: " ").first, !Self.skippedWords.contains(String(word)),
              !Self.skippedCommands.contains(command) else { return }
        let key = parsed.line
        var folder = counts[path] ?? [:]
        if folder[key] == nil, folder.count >= Self.keptCount, let least = Self.ranked(folder).last {
            folder[least] = nil
        }
        folder[key, default: 0] += 1
        counts[path] = folder
    }

    /// The commands of the folder in `path` that ran most, the most first.
    public func top(path: String) -> [String] {
        Array(Self.ranked(counts[path] ?? [:]).prefix(Self.shownCount))
    }

    /// How often the command `line` of `top(path:)` ran in the folder in `path`.
    public func count(of line: String, path: String) -> Int {
        counts[path]?[line] ?? 0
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

/// A command of a folder and the subfolder where it ran, like `npm start` in `ui`. `FolderCommands` saves it as one line,
/// `cd ui && npm start`, so that the counts of older versions keep their meaning: a command of the root of the folder.
public struct FolderCommand: Equatable, Sendable {
    /// The subfolder, relative to the root of the folder, or empty for the root.
    public let folder: String
    public let command: String

    public init(folder: String, command: String) {
        self.folder = folder
        self.command = command
    }

    /// Reads a saved line. A line that does not start with `cd <folder> && ` is a command of the root.
    public init(line: String) {
        guard line.hasPrefix("cd "), let (folder, rest) = Self.word(in: line.dropFirst(3)), rest.hasPrefix(" && "),
              !folder.isEmpty, !folder.hasPrefix("/") else {
            self.init(folder: "", command: line)
            return
        }
        self.init(folder: folder, command: String(rest.dropFirst(4)))
    }

    /// The line that `FolderCommands` saves.
    public var line: String { folder.isEmpty ? command : "cd " + TerminalCommand.quoted(folder) + " && " + command }

    /// The title of the button, like `ui: npm start`.
    public var title: String { folder.isEmpty ? command : folder + ": " + command }

    /// The line that a button types into a shell of the folder in `root`. The shell can be in another subfolder,
    /// so it goes to the subfolder by its full path. It works in fish, zsh and bash.
    public func line(root: String) -> String {
        folder.isEmpty ? command : "cd " + TerminalCommand.quoted(root + "/" + folder) + " && " + command
    }

    /// The first word of `text` that `TerminalCommand.quoted` wrote, without its quotes, and the text after it.
    private static func word(in text: Substring) -> (String, Substring)? {
        var word = ""
        var index = text.startIndex
        var quoted = false
        while index < text.endIndex {
            let char = text[index]
            if quoted {
                if char == "'" { quoted = false } else { word.append(char) }
            } else if char == "'" {
                quoted = true
            } else if char == "\\" {
                index = text.index(after: index)
                guard index < text.endIndex else { return nil }
                word.append(text[index])
            } else if char == " " {
                break
            } else {
                word.append(char)
            }
            index = text.index(after: index)
        }
        return quoted ? nil : (word, text[index...])
    }
}
