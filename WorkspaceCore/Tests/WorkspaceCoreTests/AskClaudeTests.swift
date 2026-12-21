import XCTest
@testable import WorkspaceCore

final class AskClaudeTests: XCTestCase {
    func testPromptHasTheProblemAndTheLog() {
        let prompt = AskClaude.prompt(problem: "The container stopped.", logPath: "/tmp/ww.log")
        XCTAssertTrue(prompt.contains("This does not work:\nThe container stopped."))
        XCTAssertTrue(prompt.contains("The full log is in /tmp/ww.log."))
    }

    func testPromptWithoutProblemAsksTheUser() {
        let prompt = AskClaude.prompt(problem: nil, logPath: nil)
        XCTAssertTrue(prompt.contains("Ask me what it is."))
        XCTAssertFalse(prompt.contains("log"))
    }

    func testCommandStartsClaudeWithThePrompt() throws {
        XCTAssertEqual(try shellWords(AskClaude.command(prompt: "it's broken")), ["claude", "it's broken"])
    }
}
