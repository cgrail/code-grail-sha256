import XCTest
@testable import WorkspaceCore

final class TerminalCommandTests: XCTestCase {
    func testContainerShellStartsFishAsDevInTheTargetFolder() throws {
        let target = Sample.worktree("project1-main", project: "project1")

        let line = TerminalCommand.containerShell(for: target)

        let words = try shellWords(line)
        XCTAssertEqual(Array(words.prefix(4)), ["/usr/bin/env", "PATH=\(HostSearchPath.value)", "container", "exec"])
        XCTAssertTrue(line.contains("--user dev --workdir \(target.path)"))
        XCTAssertTrue(words.contains("CLAUDE_CONFIG_DIR=/data/claude"))
        // Like on the Mac, where Ghostty sets it, so that Claude Code sends its notifications.
        XCTAssertTrue(words.contains("TERM_PROGRAM=ghostty"))
        XCTAssertTrue(try shellWords(TerminalCommand.vmShell(for: target)).contains("TERM_PROGRAM=ghostty"))
        XCTAssertEqual(Array(words.suffix(8)),
                       [ContainerSpec.containerName(for: target), "env", "-u", "WW_TOKEN", "fish", "--login",
                        "--init-command", TerminalCommand.fishInit])
    }

    func testMacShellIsALoginShellWithTheSafeGitOptions() throws {
        let words = try shellWords(TerminalCommand.macShell("/opt/homebrew/bin/fish"))

        XCTAssertEqual(words.first, "/usr/bin/env")
        XCTAssertTrue(words.contains("GIT_CONFIG_VALUE_0=/dev/null"))
        XCTAssertTrue(words.contains("TERM=xterm-256color"))
        XCTAssertEqual(Array(words.suffix(4)), ["/opt/homebrew/bin/fish", "-l", "--init-command", TerminalCommand.fishInit])
        let noFiles = URL(fileURLWithPath: "/none")
        XCTAssertEqual(Array(try shellWords(TerminalCommand.macShell("/bin/zsh", folder: noFiles)).suffix(3)),
                       ["COLORTERM=truecolor", "/bin/zsh", "-l"])
        XCTAssertEqual(TerminalCommand.shell(.mac(shell: "/bin/zsh"), for: Sample.worktree("a", project: "a")),
                       TerminalCommand.macShell("/bin/zsh"))
        let target = Sample.worktree("project1-main", project: "project1")
        XCTAssertEqual(TerminalCommand.shell(.container, for: target), TerminalCommand.containerShell(for: target))
    }

    func testCommandButtonsRunOnlyInTheContainerAndTheVM() {
        XCTAssertTrue(TerminalProfile.container.runsCommandButtons)
        XCTAssertTrue(TerminalProfile.vm.runsCommandButtons)
        XCTAssertFalse(TerminalProfile.mac(shell: "/bin/zsh").runsCommandButtons, "a program in the container can make up a command")
    }

    func testFishPromptMarksSendOSC133() throws {
        guard let fish = ["/opt/homebrew/bin/fish", "/usr/local/bin/fish"].first(where: FileManager.default.isExecutableFile) else {
            throw XCTSkip("fish is not installed")
        }
        let events = "emit fish_prompt; emit fish_preexec; true; emit fish_postexec"

        XCTAssertEqual(try run(fish, ["--no-config", "--init-command", TerminalCommand.fishPromptMarks, "-c", events]),
                       "\u{1B}]133;A\u{07}\u{1B}]133;C\u{07}\u{1B}]133;D;0\u{07}")
        // The fish of the Mac is version 4 or newer: it sends the marks itself.
        XCTAssertEqual(try run(fish, ["--no-config", "--init-command", TerminalCommand.fishPromptMarksBefore4, "-c", events]), "")
    }

    private func run(_ path: String, _ arguments: [String]) throws -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = arguments
        let output = Pipe()
        process.standardOutput = output
        try process.run()
        process.waitUntilExit()
        return String(decoding: output.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
    }

    func testQuotesSpacesAndQuotesForTheShell() throws {
        let words = ["/Users/me/My Projects/it's", "plain-word", "", "$HOME;rm"]

        XCTAssertEqual(try shellWords(TerminalCommand.line(words)), words)
        XCTAssertEqual(TerminalCommand.quoted("plain-word"), "plain-word")
    }

    func testFollowLogShowsTheWholeFileAndNewLines() throws {
        XCTAssertEqual(try shellWords(TerminalCommand.followLog(path: "/tmp/my log.txt")),
                       ["/usr/bin/tail", "-n", "+1", "-F", "/tmp/my log.txt"])
    }

    func testInstallGitLFSThenChecksOutTheClone() {
        XCTAssertEqual(TerminalCommand.installGitLFS(checkingOut: "/ws/my repo"),
                       "brew install git-lfs && cd '/ws/my repo' && git restore --source=HEAD :/")
    }
}
