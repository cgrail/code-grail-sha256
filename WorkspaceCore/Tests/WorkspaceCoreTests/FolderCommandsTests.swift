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

    func testEachCommandKnowsHowOftenItRan() {
        var commands = FolderCommands()
        for command in ["npm test", "npm test", "npm test", "make"] { commands.record(command, path: "/a") }
        XCTAssertEqual(commands.top(path: "/a").map { commands.count(of: $0, path: "/a") }, [3, 1])
        XCTAssertEqual(commands.count(of: "npm test", path: "/b"), 0)
    }

    func testACommandInASubfolderGetsItsOwnButton() {
        let line = try! XCTUnwrap(TerminalCommand.reportedCommand(title: "code-grail-command-in:my ui//npm start"))
        XCTAssertEqual(line, "cd 'my ui' && npm start")
        var commands = FolderCommands()
        commands.record(line, path: "/a")
        commands.record("npm start", path: "/a")
        commands.record("cd server && npm start", path: "/a")
        commands.record("cd server && ls", path: "/a")
        let shown = commands.top(path: "/a").map { FolderCommand(line: $0) }
        XCTAssertEqual(shown.map(\.title), ["my ui: npm start", "server: npm start", "npm start"])
        XCTAssertEqual(shown[0].line(root: "/a"), "cd '/a/my ui' && npm start")
        XCTAssertEqual(shown[2].line(root: "/a"), "npm start")
        XCTAssertEqual(FolderCommand(line: "cd /tmp && make").title, "cd /tmp && make", "a full path is no subfolder")
        XCTAssertEqual(FolderCommand(line: "cd 'it'\\''s' && make").folder, "it's")
        XCTAssertEqual(FolderCommand(line: "cd 'open && make").folder, "")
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
        let events = "true; emit fish_postexec 'npm install'; false; emit fish_postexec 'npm test'; true; emit fish_postexec \\a\\nb; "
            + "sh -c 'exit 130'; emit fish_postexec 'npm start'; "
            + "set __grail_root /usr; cd /usr/bin; true; emit fish_postexec 'npm start'; cd /tmp; true; emit fish_postexec 'make'"
        XCTAssertEqual(try output(fish, ["--no-config", "--init-command", TerminalCommand.fishCommandReport, "-c", events]),
                       "\u{1B}]2;code-grail-command:npm install\u{07}\u{1B}]2;code-grail-command:npm start\u{07}"
                       + "\u{1B}]2;code-grail-command-in:bin//npm start\u{07}", "a subfolder, and nothing outside the folder")
    }

    func testZshReportsOnlyTheCommandsThatSucceed() throws {
        let script = TerminalCommand.zshCommandReport + "\n"
            + "__grail_preexec 'npm install'; true; __grail_precmd; __grail_preexec 'npm test'; false; __grail_precmd; __grail_precmd; "
            + "__grail_preexec 'npm start'; (exit 130); __grail_precmd; "
            + "__grail_root=/usr; cd /usr/bin; __grail_preexec 'npm start'; true; __grail_precmd; "
            + "cd /tmp; __grail_preexec make; true; __grail_precmd; __grail_preexec 'npm test'; false; __grail_precmd; echo \" $?\""
        XCTAssertEqual(try output("/bin/zsh", ["-f", "-c", script]),
                       "\u{1B}]2;code-grail-command:npm install\u{07}\u{1B}]2;code-grail-command:npm start\u{07}"
                       + "\u{1B}]2;code-grail-command-in:bin//npm start\u{07} 1\n", "Ctrl-C ends a server, and the status stays")
    }

    func testBashReportsOnlyTheCommandsThatSucceed() throws {
        let script = "history -s old; " + TerminalCommand.bashCommandReport + "\n__grail_precmd; history -s 'npm install'; "
            + "true; __grail_precmd; __grail_precmd; history -s 'npm test'; false; __grail_precmd; history -s $'a\\nb'; __grail_precmd; "
            + "history -s 'npm start'; (exit 130); __grail_precmd; "
            + "__grail_root=/usr; cd /usr/bin; history -s 'npm start'; true; __grail_precmd; cd /tmp; history -s make; true; __grail_precmd"
        XCTAssertEqual(try output("/bin/bash", ["--norc", "--noprofile", "-c", script]),
                       "\u{1B}]2;code-grail-command:npm install\u{07}\u{1B}]2;code-grail-command:npm start\u{07}"
                       + "\u{1B}]2;code-grail-command-in:bin//npm start\u{07}")
    }

    func testZshAndBashOnTheMacReadTheStartFilesOfTheUserAndReport() throws {
        let home = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: home) }
        let folder = home.appendingPathComponent("shell")
        try TerminalCommand.writeShellFiles(to: folder)
        try "user=zsh".write(to: home.appendingPathComponent(".zshrc"), atomically: true, encoding: .utf8)
        try "user=bash".write(to: home.appendingPathComponent(".bash_profile"), atomically: true, encoding: .utf8)
        let check = "echo $user $ZDOTDIR; type __grail_precmd > /dev/null && echo report"
        XCTAssertEqual(try output("/usr/bin/env", ["-i", "HOME=" + home.path, "ZDOTDIR=" + folder.path + "/zsh",
                                                   "/bin/zsh", "-i", "-c", check]), "zsh\nreport\n")
        XCTAssertEqual(try output("/usr/bin/env", ["-i", "HOME=" + home.path, "/bin/bash",
                                                   "--rcfile", folder.path + "/bashrc", "-i", "-c", check]), "bash\nreport\n")
        XCTAssertEqual(try shellWords(TerminalCommand.macShell("/bin/zsh", folder: folder, zdotdir: "/z")).suffix(4),
                       ["ZDOTDIR=" + folder.path + "/zsh", "GRAIL_ZDOTDIR=/z", "/bin/zsh", "-l"])
        XCTAssertEqual(try shellWords(TerminalCommand.macShell("/bin/bash", folder: folder)).suffix(3),
                       ["/bin/bash", "--rcfile", folder.path + "/bashrc"])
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
