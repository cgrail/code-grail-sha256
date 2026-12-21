import XCTest
@testable import WorkspaceCore

final class ClaudeChatTests: XCTestCase {
    func testAnAnswerContinuesItsSession() async throws {
        let runner = FakeRunner()
        runner.on(["sh"], output: #"{"type":"result","is_error":false,"result":"pong","session_id":"s2"}"#)
        let answer = try await ClaudeChat.ask("ping", in: "/work", sessionID: "s1", readableFolder: nil, runner: runner)
        XCTAssertEqual(answer.text, "pong")
        XCTAssertEqual(answer.sessionID, "s2")
        XCTAssertEqual(Array(runner.calls[0].suffix(4)), ["ping", "/work", "s1", ""])
        XCTAssertTrue(ClaudeChat.script.contains("--tools Read,Grep,Glob --strict-mcp-config -- \"$1\""),
                      "Claude can only read, and the question is not a tool name")
    }

    func testAnErrorOfClaudeThrowsItsText() async {
        let runner = FakeRunner()
        runner.on(["sh"], status: 1, output: #"{"is_error":true,"result":"Not logged in"}"#)
        do {
            _ = try await ClaudeChat.ask("ping", in: "/work", sessionID: nil, readableFolder: nil, runner: runner)
            XCTFail("expected an error")
        } catch {
            XCTAssertTrue(error.localizedDescription.hasSuffix("Not logged in"))
        }
        let missing = FakeRunner()
        missing.on(["sh"], status: 127, errorOutput: "claude: not found")
        do {
            _ = try await ClaudeChat.ask("ping", in: "/", sessionID: nil, readableFolder: nil, runner: missing)
            XCTFail("expected an error")
        } catch {
            XCTAssertTrue(error.localizedDescription.hasSuffix("claude: not found"))
        }
    }

    func testTheChatKeepsQuestionsAnswersAndTheSession() {
        var chat = ClaudeChat()
        chat.start("ping")
        XCTAssertTrue(chat.isAsking)
        chat.finish(.success(("pong", "s1")))
        chat.start("again")
        chat.finish(.failure(CommandError(command: "claude -p", result: CommandResult(status: 1, output: "down"))))
        XCTAssertFalse(chat.isAsking)
        XCTAssertEqual(chat.messages.map(\.role), [.user, .claude, .user, .error])
        XCTAssertEqual(chat.sessionID, "s1", "an error keeps the session")
    }

    func testTheChatIsTheFirstModeAndOldSettingsGetIt() throws {
        XCTAssertEqual(ClaudeMode.allCases.map(\.title), ["Chat", "Terminal"])
        XCTAssertEqual(try JSONDecoder().decode(AppSettings.self, from: Data("{}".utf8)).claudeMode, .chat)
    }

    func testChatTabsKeepOneChatAndMoveTheSelection() {
        var tabs = ClaudeChats()
        let first = tabs.selectedID
        XCTAssertEqual(tabs.selected.title, "New Chat")
        tabs.add()
        let second = tabs.selectedID
        tabs.update(second) { $0.start("Why does the container not start?\nMore text") }
        XCTAssertEqual(tabs.selected.title, "Why does the container not sta…")
        tabs.selectedID = first
        tabs.close(first)
        XCTAssertEqual(tabs.selectedID, second, "the next chat gets the selection")
        tabs.close(second)
        XCTAssertEqual(tabs.chats.count, 1, "the last chat becomes empty")
        XCTAssertNotEqual(tabs.selectedID, second)
        tabs.update(second) { $0.start("late") }
        XCTAssertTrue(tabs.selected.messages.isEmpty, "an answer to a closed chat goes nowhere")
    }
}
