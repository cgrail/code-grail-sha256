import Foundation
import Security
import WorkspaceCore

/// Small system helpers for editor sessions: free ports, tokens and the check if the editor answers.
enum EditorSupport {
    /// `~/.claude` of the Mac, with the copy of its settings in
    /// `~/Library/Application Support/CodeGrail/claude-settings`.
    static func hostClaude() throws -> HostClaude {
        try HostClaude.prepare(claudeDir: FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".claude"),
                               stagingDir: AppFolders.applicationSupport.appendingPathComponent("claude-settings"))
    }

    /// Tells if no program listens on `port` of 127.0.0.1.
    static func isFree(_ port: Int) -> Bool { bindable(port: port) != nil }

    /// Asks the system for a free TCP port on 127.0.0.1.
    static func freePort() -> Int? { bindable(port: 0) }

    /// Binds a socket to `port` of 127.0.0.1, 0 for any port, and returns the bound port, or `nil` when it is in use.
    private static func bindable(port: Int) -> Int? {
        let socketHandle = socket(AF_INET, SOCK_STREAM, 0)
        guard socketHandle >= 0 else { return nil }
        defer { close(socketHandle) }

        var address = sockaddr_in()
        address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        address.sin_family = sa_family_t(AF_INET)
        address.sin_port = UInt16(port).bigEndian
        address.sin_addr.s_addr = inet_addr("127.0.0.1")

        let bound = withUnsafePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                bind(socketHandle, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        guard bound == 0 else { return nil }

        var length = socklen_t(MemoryLayout<sockaddr_in>.size)
        let named = withUnsafeMutablePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                getsockname(socketHandle, $0, &length)
            }
        }
        guard named == 0 else { return nil }
        return Int(UInt16(bigEndian: address.sin_port))
    }

    /// A random token for the connection between the web view and the editor.
    static func newToken() -> String {
        (0..<32).map { _ in String(format: "%02x", UInt8.random(in: 0...255)) }.joined()
    }

    /// Tells if the editor answers at `url` and the VS Code server is ready.
    static func isReachable(_ url: URL) async -> Bool {
        var request = URLRequest(url: url)
        request.timeoutInterval = 3
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              let http = response as? HTTPURLResponse else { return false }
        return EditorWait.isEditorPage(status: http.statusCode, body: String(decoding: data, as: UTF8.self))
    }
}

/// The git token that the settings of version 0.3 and older kept in the Keychain. The GitHub CLI sign-in replaces it.
enum OldGitToken {
    static func delete() {
        for service in ["de.grails.CodeGrail.git-token", "de.grails.WorktreeWorkspace.git-token"] {
            SecItemDelete([kSecClass as String: kSecClassGenericPassword,
                           kSecAttrService as String: service] as CFDictionary)
        }
    }
}
