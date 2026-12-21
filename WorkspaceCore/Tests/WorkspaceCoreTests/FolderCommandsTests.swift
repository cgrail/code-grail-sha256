import XCTest
@testable import WorkspaceCore

final class FolderCommandsTests: XCTestCase {
    func testTheCommandsThatRanMostComeFirstPerFolder() {
        var commands = FolderCommands()
        for command in ["npm test", "npm install", " npm install ", "ls -la", "git status", "make", "b", "a", "c", "d"] {
            commands.record(command, path: "/a")
        }
        commands.record("mvn clean install", path: "/b")
        XCTAssertEqual(commands.top(path: "/a"), ["npm install", "a", "b", "c", "d"])
        XCTAssertEqual(commands.top(path: "/b"), ["mvn clean install"])
        XCTAssertEqual(commands.top(path: "/none"), [])
    }

    func testAFullFolderDropsTheCommandWithTheLowestCount() {
        var commands = FolderCommands()
        commands.record("keep", path: "/a")
        commands.record("keep", path: "/a")
        for index in 1..<FolderCommands.keptCount { commands.record("run \(index)", path: "/a") }
        commands.record("new", path: "/a")
        XCTAssertEqual(commands.counts["/a"]?.count, FolderCommands.keptCount)
        XCTAssertEqual(commands.counts["/a"]?["new"], 1)
        XCTAssertEqual(commands.counts["/a"]?["keep"], 2)
    }

    func testCountsStayAfterARestart() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".json")
        defer { try? FileManager.default.removeItem(at: url) }
        var commands = FolderCommands()
        commands.record("npm install", path: "/a")
        try commands.save(to: url)
        XCTAssertEqual(FolderCommands.load(from: url), commands)
        XCTAssertEqual(FolderCommands.load(from: url.appendingPathExtension("missing")), FolderCommands())
    }

    func testOnlyTitlesWithTheMarkAreCommands() {
        XCTAssertEqual(TerminalCommand.reportedCommand(title: "code-grail-command:npm i; npm test"), "npm i; npm test")
        XCTAssertNil(TerminalCommand.reportedCommand(title: "fish /app"))
    }

    func testFishReportsOnlyTheCommandsThatSucceed() throws {
        guard let fish = ["/opt/homebrew/bin/fish", "/usr/local/bin/fish"].first(where: FileManager.default.isExecutableFile) else {
            throw XCTSkip("fish is not installed")
        }
        let events = "true; emit fish_postexec 'npm install'; false; emit fish_postexec 'npm test'; true; emit fish_postexec \\a\\nb"
        XCTAssertEqual(try output(fish, ["--no-config", "--init-command", TerminalCommand.fishCommandReport, "-c", events]),
                       "\u{1B}]2;code-grail-command:npm install\u{07}")
    }

    func testZshReportsOnlyTheCommandsThatSucceed() throws {
        let script = TerminalCommand.zshCommandReport + "\n"
            + "__grail_preexec 'npm install'; true; __grail_precmd; __grail_preexec 'npm test'; false; __grail_precmd; __grail_precmd"
        XCTAssertEqual(try output("/bin/zsh", ["-f", "-c", script]), "\u{1B}]2;code-grail-command:npm install\u{07}")
    }

    private func output(_ path: String, _ arguments: [String]) throws -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = arguments
        let pipe = Pipe()
        process.standardOutput = pipe
        try process.run()
        process.waitUntilExit()
        return String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
    }
}
