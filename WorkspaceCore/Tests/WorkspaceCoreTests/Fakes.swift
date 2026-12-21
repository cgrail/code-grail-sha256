import Foundation
@testable import WorkspaceCore

/// Records every command and answers with the first matching rule.
final class FakeRunner: CommandRunner, @unchecked Sendable {
    struct Rule {
        let matches: ([String]) -> Bool
        let result: CommandResult
    }

    private let lock = NSLock()
    private var rules: [Rule] = []
    private var recorded: [[String]] = []

    /// Answers commands whose words start with `prefix`.
    func on(_ prefix: [String], status: Int32 = 0, output: String = "", errorOutput: String = "") {
        lock.lock(); defer { lock.unlock() }
        rules.append(Rule(matches: { Array($0.prefix(prefix.count)) == prefix },
                          result: CommandResult(status: status, output: output, errorOutput: errorOutput)))
    }

    var calls: [[String]] {
        lock.lock(); defer { lock.unlock() }
        return recorded
    }

    func run(_ tool: String, _ arguments: [String]) async throws -> CommandResult {
        let words = [tool] + arguments
        return lock.withLock {
            recorded.append(words)
            return rules.first(where: { $0.matches(words) })?.result ?? CommandResult(status: 0, output: "")
        }
    }
}

struct FakeFolders: FolderReader {
    var subfolders: [String: [String]] = [:]
    var folders: Set<String> = []

    func subfolderNames(of path: String) -> [String] { subfolders[path] ?? [] }
    func isFolder(_ path: String) -> Bool { folders.contains(path) }
}

/// A value that closures on other threads change, behind a lock.
final class Locked<Value>: @unchecked Sendable {
    private let lock = NSLock()
    private var value: Value

    init(_ value: Value) { self.value = value }

    func change(_ body: (inout Value) -> Void) { lock.withLock { body(&value) } }
    var current: Value { lock.withLock { value } }
}

/// A report that records the events, and a function that returns them.
func eventRecorder() -> (StartReport, () -> [StartEvent]) {
    let events = Locked<[StartEvent]>([])
    return ({ event in events.change { $0.append(event) } }, { events.current })
}

enum Sample {
    static let root = "/Users/me/ws"

    static var spec: ContainerSpec {
        ContainerSpec(target: worktree("project1-main", project: "project1"), settings: .defaults,
                      hostPort: 1, token: "secret-token", gitIdentity: nil, gitToken: "secret-git")
    }

    static func project(_ name: String, worktrees: [EditorTarget] = []) -> Project {
        let path = root + "/" + name
        let main = EditorTarget(path: path, name: name, branch: "main", kind: .mainCheckout, projectPath: path)
        return Project(name: name, path: path, mainCheckout: main, worktrees: worktrees)
    }

    static func worktree(_ name: String, project: String, branch: String = "main") -> EditorTarget {
        EditorTarget(path: root + "/worktrees/" + name, name: name, branch: branch,
                     kind: .worktree, projectPath: root + "/" + project)
    }
}

/// The words that `/bin/sh` makes of `line`.
func shellWords(_ line: String) throws -> [String] {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/bin/sh")
    let script = #"eval "set -- $1"; for word in "$@"; do printf '%s\0' "$word"; done"#
    process.arguments = ["-c", script, "sh", line]
    let output = Pipe()
    process.standardOutput = output
    try process.run()
    process.waitUntilExit()
    let data = output.fileHandleForReading.readDataToEndOfFile()
    return String(decoding: data, as: UTF8.self).split(separator: "\0", omittingEmptySubsequences: false)
        .dropLast().map(String.init)
}
