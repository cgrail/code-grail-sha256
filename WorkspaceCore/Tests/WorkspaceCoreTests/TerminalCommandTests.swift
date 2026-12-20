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
        XCTAssertEqual(Array(words.suffix(6)),
                       [ContainerSpec.containerName(for: target), "env", "-u", "WW_TOKEN", "fish", "--login"])
    }

    func testMacShellIsALoginShellWithTheSafeGitOptions() throws {
        let words = try shellWords(TerminalCommand.macShell("/opt/homebrew/bin/fish"))

        XCTAssertEqual(words.first, "/usr/bin/env")
        XCTAssertTrue(words.contains("GIT_CONFIG_VALUE_0=/dev/null"))
        XCTAssertTrue(words.contains("TERM=xterm-256color"))
        XCTAssertEqual(Array(words.suffix(2)), ["/opt/homebrew/bin/fish", "-l"])
        XCTAssertEqual(TerminalCommand.shell(.mac(shell: "/bin/zsh"), for: Sample.worktree("a", project: "a")),
                       TerminalCommand.macShell("/bin/zsh"))
        let target = Sample.worktree("project1-main", project: "project1")
        XCTAssertEqual(TerminalCommand.shell(.container, for: target), TerminalCommand.containerShell(for: target))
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

    func testInstallGitLFSThenChecksOutTheClone() throws {
        let words = try shellWords(TerminalCommand.installGitLFS(checkingOut: "/ws/my repo"))

        XCTAssertEqual(Array(words.prefix(2)), ["/bin/sh", "-c"])
        XCTAssertEqual(words.count, 3)
        XCTAssertEqual(words[2], "PATH=\(HostSearchPath.value); export PATH; brew install git-lfs && cd '/ws/my repo'"
                       + " && git restore --source=HEAD :/")
    }
}
