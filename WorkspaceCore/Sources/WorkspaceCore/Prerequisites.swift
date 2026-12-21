import Foundation

/// A tool or setting on the Mac that the app needs.
public struct Prerequisite: Identifiable, Equatable, Sendable {
    public enum Item: String, CaseIterable, Sendable {
        case containerTool, git, gitIdentity, gitHubCLI, gitHubSignIn, gitLFS, claudeCode, tart
    }

    public let item: Item
    public let isMet: Bool
    public var id: Item { item }

    public init(item: Item, isMet: Bool) {
        self.item = item
        self.isMet = isMet
    }

    public var title: String {
        switch item {
        case .containerTool: return "Apple's container tool"
        case .git: return "Git"
        case .gitIdentity: return "Git name and email"
        case .gitHubCLI: return "GitHub CLI"
        case .gitHubSignIn: return "GitHub CLI sign-in"
        case .gitLFS: return "Git LFS"
        case .claudeCode: return "Claude Code on the Mac"
        case .tart: return "Tart"
        }
    }

    /// The app cannot show the projects without a required item. The others are for some features only.
    /// Without the container tool, the projects that select **Container** do not start.
    public var isRequired: Bool { [.git, .gitIdentity].contains(item) }

    /// What the item is for and how to get it.
    public var help: String {
        switch item {
        case .containerTool: return "Runs projects in Linux containers. Only for the projects that select Container. Install the signed package."
        case .git: return "Lists and adds worktrees. Install the command line tools of Xcode."
        case .gitIdentity: return "Signs the commits in the containers. Run in Terminal: git config --global user.name \"Your Name\" and git config --global user.email you@example.com"
        case .gitHubCLI: return "Clones projects from GitHub and fetches branches. Needs Homebrew."
        case .gitHubSignIn: return "Gives the GitHub CLI access to your repositories."
        case .gitLFS: return "Some repositories keep large files with Git LFS. A clone of such a repository fails without it. Needs Homebrew."
        case .claudeCode: return "Answers your questions when something does not work. The containers have their own Claude Code."
        case .tart: return "Runs projects in macOS VMs, for example for Xcode builds. Only for the projects that select macOS VM. Needs Homebrew."
        }
    }

    /// A command line that installs or sets up the item. A terminal on the Mac types it into the login shell.
    /// `nil` when the user must do it.
    public var setupCommand: String? {
        switch item {
        case .containerTool, .gitIdentity: return nil
        case .git: return "xcode-select --install"
        case .gitHubCLI: return "brew install gh && gh auth login"
        case .gitHubSignIn: return "gh auth login"
        case .gitLFS: return "brew install git-lfs"
        case .claudeCode: return "curl -fsSL https://claude.ai/install.sh | bash"
        case .tart: return TartVM.installCommand
        }
    }

    /// A download page, when the item has no install command.
    public var downloadURL: URL? { item == .containerTool ? ContainerManager.downloadURL : nil }
}

/// Checks all prerequisites on the Mac before the user starts to work.
public struct PrerequisiteCheck: Sendable {
    let runner: CommandRunner

    public init(runner: CommandRunner) {
        self.runner = runner
    }

    public func run() async -> [Prerequisite] {
        let hasGitHubCLI = await succeeds("gh", ["--version"])
        let checks: [(Prerequisite.Item, Bool)] = [
            (.containerTool, await succeeds(ContainerManager.tool, ["--version"])),
            (.git, await succeeds("git", ["--version"])),
            (.gitIdentity, await ContainerManager(runner: runner).gitIdentity() != nil),
            (.gitHubCLI, hasGitHubCLI),
            (.gitHubSignIn, hasGitHubCLI ? await succeeds("gh", ["auth", "status"]) : false),
            (.gitLFS, await succeeds("git", ["lfs", "version"])),
            (.claudeCode, await succeeds("/bin/sh", ["-c", AskClaude.findClaude + " && command -v claude"])),
            (.tart, await succeeds(TartVM.tool, ["--version"])),
        ]
        return checks.map { Prerequisite(item: $0.0, isMet: $0.1) }
    }

    private func succeeds(_ tool: String, _ arguments: [String]) async -> Bool {
        (try? await runner.run(tool, arguments))?.succeeded ?? false
    }
}
