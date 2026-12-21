import SwiftUI
import WorkspaceCore

/// Log files that a `LogTerminal` shows. They are in the temporary folder and only grow,
/// so that the terminal can follow them.
enum LogFile {
    static let folder = FileManager.default.temporaryDirectory.appendingPathComponent("code-grail-logs")

    static func create(name: String) -> String {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let path = folder.appendingPathComponent("\(name)-\(UUID().uuidString.prefix(8)).log").path
        FileManager.default.createFile(atPath: path, contents: nil)
        return path
    }

    static func append(_ text: String, to path: String) {
        guard !text.isEmpty, let handle = FileHandle(forWritingAtPath: path) else { return }
        defer { try? handle.close() }
        _ = try? handle.seekToEnd()
        try? handle.write(contentsOf: Data(text.utf8))
    }
}

/// A log file in a Ghostty terminal. The terminal follows new lines and shows progress lines and colors
/// as a terminal does.
struct LogTerminal: View {
    let path: String
    /// `nil` fills the space that the view gets.
    var height: CGFloat? = 300
    @State private var terminal: TerminalSurfaceView?

    var body: some View {
        ZStack {
            if let terminal { KeptAliveView(view: terminal) }
        }
        .frame(maxWidth: height == nil ? .infinity : 820, maxHeight: height == nil ? .infinity : nil)
        .frame(height: height)
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .task(id: path) {
            terminal = TerminalSurfaceView(command: TerminalCommand.followLog(path: path))
        }
    }
}
