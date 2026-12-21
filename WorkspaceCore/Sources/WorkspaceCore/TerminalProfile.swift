import Foundation

/// The shell that a terminal pane runs: fish in the container, zsh in the VM, or a shell on the Mac.
public enum TerminalProfile: Hashable, Sendable {
    case container
    case vm
    case mac(shell: String)

    /// The value in `AppSettings.defaultTerminal`: `container` or the path of the shell on the Mac.
    public var id: String {
        switch self {
        case .container: "container"
        case .vm: "vm"
        case .mac(let shell): shell
        }
    }

    public init(id: String) {
        self = id == "container" ? .container : id == "vm" ? .vm : .mac(shell: id)
    }

    /// For example `fish · Container` or `zsh · Mac`.
    public var title: String {
        switch self {
        case .container: "fish · Container"
        case .vm: "zsh · VM"
        case .mac(let shell): (shell as NSString).lastPathComponent + " · Mac"
        }
    }

    public var isContainer: Bool { self == .container }

    /// `true` for the container and the VM: the shells that end when the editor of the folder stops.
    public var isSandbox: Bool { self == .container || self == .vm }

    /// `true` when a command button runs its command with Return: in the container and the VM. In a shell on the Mac,
    /// a button only types it, because each program in a terminal can make up a command (`TerminalCommand.mark`).
    public var runsCommandButtons: Bool { isSandbox }

    /// The sandbox shell of a folder of `runtime`: the container, the VM, or the first shell on the Mac.
    public static func sandbox(_ runtime: FolderRuntime, macShells: [String]) -> TerminalProfile {
        switch runtime {
        case .container: .container
        case .vm: .vm
        case .mac: macShells.first.map { .mac(shell: $0) } ?? .mac(shell: "/bin/zsh")
        }
    }

    /// The profile for a folder of `runtime`: a sandbox shell becomes the one of the folder.
    public func on(_ runtime: FolderRuntime, macShells: [String]) -> TerminalProfile {
        isSandbox ? Self.sandbox(runtime, macShells: macShells) : self
    }

    /// The sandbox of the folder and the shells on the Mac, for the menu of the terminal. A folder on the Mac has only the shells on the Mac.
    public static func all(macShells: [String], runtime: FolderRuntime = .container) -> [TerminalProfile] {
        (runtime == .mac ? [] : [sandbox(runtime, macShells: macShells)]) + macShells.map { .mac(shell: $0) }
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
