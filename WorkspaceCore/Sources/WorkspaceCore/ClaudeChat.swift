import Foundation

/// How **Claude** in the sidebar shows Claude Code: as a chat, or in a terminal.
public enum ClaudeMode: String, Codable, CaseIterable, Sendable {
    case chat
    case terminal

    public var title: String {
        switch self {
        case .chat: return "Chat"
        case .terminal: return "Terminal"
        }
    }
}

/// A chat with Claude Code on the Mac. Each question runs `claude -p` and continues the session of the last answer.
/// Claude can only read files and has no MCP servers, because text in a folder can hold instructions.
public struct ClaudeChat: Identifiable, Sendable {
    public struct Message: Identifiable, Equatable, Sendable {
        public enum Role: Sendable { case user, claude, error }
        public let id = UUID()
        public let role: Role
        public let text: String
    }

    /// Each chat has its own id, so an answer to an old chat does not go into a new chat.
    public let id = UUID()
    public private(set) var messages: [Message] = []
    /// The session of Claude Code that the next question continues.
    public private(set) var sessionID: String?
    public private(set) var isAsking = false

    public init() {}

    /// Adds the question of the user.
    public mutating func start(_ question: String) {
        messages.append(Message(role: .user, text: question))
        isAsking = true
    }

    /// Adds the answer of Claude, or the error.
    public mutating func finish(_ result: Result<(text: String, sessionID: String?), Error>) {
        isAsking = false
        switch result {
        case .success(let answer):
            messages.append(Message(role: .claude, text: answer.text))
            sessionID = answer.sessionID ?? sessionID
        case .failure(let error):
            messages.append(Message(role: .error, text: error.localizedDescription))
        }
    }

    /// $1 the question, $2 the folder, $3 the session to continue, $4 one more folder that Claude can read.
    /// `--tools` and `--add-dir` take more than one value, so `--` ends them before the question.
    static let script = AskClaude.findClaude + #"; cd "$2" || exit 1; exec claude -p --output-format json"#
        + #" ${3:+--resume "$3"} ${4:+--add-dir "$4"} --tools Read,Grep,Glob --strict-mcp-config -- "$1""#

    /// Asks Claude Code `question` in `folder`, and gives the answer and its session.
    public static func ask(_ question: String, in folder: String, sessionID: String?, readableFolder: String?,
                           runner: CommandRunner) async throws -> (text: String, sessionID: String?) {
        let result = try await runner.run("sh", ["-c", script, "sh", question, folder, sessionID ?? "", readableFolder ?? ""])
        struct Output: Decodable {
            let result: String?
            let session_id: String?
            let is_error: Bool?
        }
        guard let output = try? JSONDecoder().decode(Output.self, from: Data(result.output.utf8)) else {
            throw CommandError(command: "claude -p", result: result)
        }
        guard let text = output.result, output.is_error != true else {
            throw CommandError(command: "claude -p", result: CommandResult(status: result.status, output: output.result ?? result.output))
        }
        return (text, output.session_id)
    }
}

extension ClaudeChat {
    /// The name of the tab: the first line of the first question, or **New Chat**.
    public var title: String {
        guard let first = messages.first(where: { $0.role == .user })?.text.split(separator: "\n").first else { return "New Chat" }
        return first.count > 30 ? first.prefix(30) + "…" : String(first)
    }
}

/// The tabs of **Claude** in **Chat**. There is always at least one chat.
public struct ClaudeChats: Sendable {
    public private(set) var chats = [ClaudeChat()]
    public var selectedID: UUID

    public init() { selectedID = chats[0].id }

    public var selected: ClaudeChat { chats.first { $0.id == selectedID } ?? chats[0] }

    /// Adds an empty chat and selects it.
    public mutating func add() {
        chats.append(ClaudeChat())
        selectedID = chats[chats.count - 1].id
    }

    /// Closes the chat `id`. The next chat gets the selection, else the chat before. The last chat becomes empty.
    public mutating func close(_ id: UUID) {
        guard let index = chats.firstIndex(where: { $0.id == id }) else { return }
        chats.remove(at: index)
        if chats.isEmpty { chats = [ClaudeChat()] }
        if selectedID == id { selectedID = chats[min(index, chats.count - 1)].id }
    }

    /// Changes the chat `id`. A closed chat stays closed, so a late answer goes nowhere.
    public mutating func update(_ id: UUID, _ change: (inout ClaudeChat) -> Void) {
        if let index = chats.firstIndex(where: { $0.id == id }) { change(&chats[index]) }
    }
}
