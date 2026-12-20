import Foundation

/// The shell that a terminal pane runs: fish in the container, or a shell on the Mac.
public enum TerminalProfile: Hashable, Sendable {
    case container
    case mac(shell: String)

    /// The value in `AppSettings.defaultTerminal`: `container` or the path of the shell on the Mac.
    public var id: String {
        switch self {
        case .container: "container"
        case .mac(let shell): shell
        }
    }

    public init(id: String) {
        self = id == "container" ? .container : .mac(shell: id)
    }

    /// For example `fish · Container` or `zsh · Mac`.
    public var title: String {
        switch self {
        case .container: "fish · Container"
        case .mac(let shell): (shell as NSString).lastPathComponent + " · Mac"
        }
    }

    public var isContainer: Bool { self == .container }

    /// The profile for a folder without a container: the first shell on the Mac in place of the container.
    public func withoutContainer(macShells: [String]) -> TerminalProfile {
        isContainer ? macShells.first.map { .mac(shell: $0) } ?? .mac(shell: "/bin/zsh") : self
    }

    /// The container and the shells on the Mac, for the menu of the terminal. A folder without a container has only the shells on the Mac.
    public static func all(macShells: [String], usesContainer: Bool = true) -> [TerminalProfile] {
        (usesContainer ? [.container] : []) + macShells.map { .mac(shell: $0) }
    }

    /// The shell on the Mac for the Mac button: the default terminal if it is on the Mac, else the first shell.
    public static func mac(default id: String, macShells: [String]) -> TerminalProfile? {
        let saved = saved(id, macShells: macShells)
        return saved.isContainer ? macShells.first.map { .mac(shell: $0) } : saved
    }

    /// The profile of `id`. If its shell is not on the Mac any more, the container.
    public static func saved(_ id: String, macShells: [String]) -> TerminalProfile {
        let profile = TerminalProfile(id: id)
        return all(macShells: macShells).contains(profile) ? profile : .container
    }
}

/// The shells on the Mac that a terminal can run.
public enum MacShells {
    static let candidates = ["/opt/homebrew/bin/fish", "/usr/local/bin/fish", "/bin/zsh", "/bin/bash"]

    /// The installed shells: fish first, then the login shell, then the others. One path for each name.
    public static func available(loginShell: String,
                                 isInstalled: (String) -> Bool = FileManager.default.isExecutableFile) -> [String] {
        let fish = candidates.filter { $0.hasSuffix("/fish") }
        var names: Set<String> = []
        return (fish + [loginShell] + candidates).filter { path in
            isInstalled(path) && names.insert((path as NSString).lastPathComponent).inserted
        }
    }
}
