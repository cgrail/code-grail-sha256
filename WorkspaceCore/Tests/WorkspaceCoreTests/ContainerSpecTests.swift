import XCTest
@testable import WorkspaceCore

final class ContainerSpecTests: XCTestCase {
    private let worktree = Sample.worktree("project1-main", project: "project1")
    private let identity = GitIdentity(name: "Christian", email: "c@example.com")

    private func spec(_ target: EditorTarget, settings: AppSettings = .defaults) -> ContainerSpec {
        ContainerSpec(target: target, settings: settings, hostPort: 51000, token: "abc", gitIdentity: identity)
    }

    private func values(after flag: String, in args: [String]) -> [String] {
        args.indices.filter { args[$0] == flag && $0 + 1 < args.count }.map { args[$0 + 1] }
    }

    func testWorktreeMountsItsFolderAndTheProjectGitFolder() {
        let args = spec(worktree).runArguments
        let volumes = values(after: "--volume", in: args)
        XCTAssertTrue(volumes.contains("\(worktree.path):\(worktree.path)"))
        XCTAssertTrue(volumes.contains("\(Sample.root)/project1/.git:\(Sample.root)/project1/.git"))
        XCTAssertFalse(volumes.contains("\(Sample.root)/project1:\(Sample.root)/project1"))
    }

    func testMainCheckoutMountsOnlyItsFolder() {
        let main = Sample.project("project1").mainCheckout
        XCTAssertEqual(spec(main).hostMounts, [main.path])
    }

    func testSharedAndOwnVolumes() {
        let volumes = values(after: "--volume", in: spec(worktree).runArguments)
        let shared = SharedFolders.standard.root
        XCTAssertTrue(volumes.contains("\(shared)/vscode-cli:/data/cli"))
        XCTAssertTrue(volumes.contains("\(shared)/vscode-extensions:/data/extensions"))
        XCTAssertTrue(volumes.contains("\(shared)/claude:/data/claude"))
        XCTAssertTrue(volumes.contains(ContainerSpec.dataVolumeName(for: worktree) + ":/data/server"))
    }

    func testLimitsAndPortWithDefaults() {
        let args = spec(worktree).runArguments
        XCTAssertEqual(values(after: "--cpus", in: args), ["4"])
        XCTAssertEqual(values(after: "--memory", in: args), ["4G"])
        XCTAssertEqual(values(after: "--publish", in: args), ["127.0.0.1:51000:8000"])
        XCTAssertEqual(values(after: "--cap-drop", in: args), ["ALL"])
        XCTAssertEqual(values(after: "--cap-add", in: args), ["CHOWN", "SETUID", "SETGID", "SETPCAP", "NET_ADMIN", "NET_RAW"])
        XCTAssertTrue(args.contains("--read-only"))
        XCTAssertEqual(values(after: "--tmpfs", in: args), ["/tmp", "/run", "/home/dev"])
        XCTAssertEqual(args.last, ContainerImage.standard.tag)
        XCTAssertEqual(values(after: "--workdir", in: args), [worktree.path])
    }

    func testStoppedContainerStaysForItsOutput() {
        XCTAssertFalse(spec(worktree).runArguments.contains("--rm"))
    }

    func testFirewallAndReadOnlyOff() {
        var settings = AppSettings.defaults
        settings.firewallEnabled = false
        settings.readOnlyRoot = false
        let args = spec(worktree, settings: settings).runArguments
        XCTAssertFalse(args.contains("NET_ADMIN"))
        XCTAssertFalse(args.contains("--read-only"))
        XCTAssertTrue(values(after: "--env", in: args).contains("WW_FIREWALL=off"))
    }

    func testClaudeCodeTurnsOffTheAIFeaturesOfVSCode() {
        var settings = AppSettings.defaults
        func editorSettings() -> String? {
            values(after: "--env", in: spec(worktree, settings: settings).runArguments)
                .first { $0.hasPrefix("WW_EDITOR_SETTINGS=") }
        }
        XCTAssertEqual(editorSettings()?.contains(#""chat.disableAIFeatures":true"#), true)
        settings.editorAssistant = .copilot
        XCTAssertEqual(editorSettings()?.contains(#""chat.disableAIFeatures":null"#), true)
    }

    func testEnvironment() {
        var settings = AppSettings.defaults
        settings.extraAllowedHosts = ["registry.npmjs.org", "*.example.com", "pypi.org"]
        let env = values(after: "--env", in: spec(worktree, settings: settings).runArguments)
        XCTAssertTrue(env.contains("WW_TOKEN=abc"))
        XCTAssertTrue(env.contains("WW_FIREWALL=on"))
        XCTAssertTrue(env.contains("WW_EXTRA_HOSTS=registry.npmjs.org,pypi.org"))
        XCTAssertTrue(env.contains("GIT_AUTHOR_NAME=Christian"))
        XCTAssertTrue(env.contains("GIT_COMMITTER_EMAIL=c@example.com"))
    }

    func testNoGitIdentityGivesNoGitVariables() {
        let plain = ContainerSpec(target: worktree, settings: .defaults, hostPort: 1, token: "t", gitIdentity: nil)
        XCTAssertFalse(plain.runArguments.contains { $0.hasPrefix("GIT_") })
    }

    func testTokenGivesPushAccessToTheGitHost() {
        var settings = AppSettings.defaults
        settings.gitHost = " github.com "
        let push = ContainerSpec(target: worktree, settings: settings, hostPort: 1, token: "t",
                                 gitIdentity: nil, gitToken: "secret")
        let env = values(after: "--env", in: push.runArguments)
        XCTAssertTrue(env.contains("WW_EXTRA_HOSTS=github.com"))
        XCTAssertTrue(env.contains("WW_GIT_HOST=github.com"))
        XCTAssertTrue(env.contains("WW_GIT_TOKEN=secret"))
        XCTAssertTrue(env.contains("GIT_CONFIG_COUNT=2"))
        XCTAssertTrue(env.contains("GIT_CONFIG_KEY_0=url.https://github.com/.insteadOf"))
        XCTAssertTrue(env.contains("GIT_CONFIG_VALUE_0=git@github.com:"))
        XCTAssertTrue(env.contains("GIT_CONFIG_VALUE_1=ssh://git@github.com/"))

        settings.extraAllowedHosts = ["github.com"]
        let listed = ContainerSpec(target: worktree, settings: settings, hostPort: 1, token: "t",
                                   gitIdentity: nil, gitToken: "secret")
        XCTAssertEqual(listed.extraAllowedHosts, ["github.com"])
    }

    func testNoTokenOrNoHostGivesNoPushAccess() {
        var settings = AppSettings.defaults
        XCTAssertNil(ContainerSpec(target: worktree, settings: settings, hostPort: 1, token: "t",
                                   gitIdentity: nil, gitToken: "").pushHost)
        settings.gitHost = " "
        let noHost = ContainerSpec(target: worktree, settings: settings, hostPort: 1, token: "t",
                                   gitIdentity: nil, gitToken: "secret")
        XCTAssertNil(noHost.pushHost)
        XCTAssertFalse(noHost.runArguments.contains { $0.contains("secret") })
        XCTAssertEqual(noHost.extraAllowedHosts, AppSettings.defaults.extraAllowedHosts)
    }

    func testContainerNameIsStableAndSafe() {
        let name = ContainerSpec.containerName(for: worktree)
        XCTAssertEqual(name, ContainerSpec.containerName(for: worktree))
        XCTAssertTrue(name.hasPrefix("ww-project1-main-"))
        XCTAssertTrue(name.allSatisfy { $0.isLowercase || $0.isNumber || $0 == "-" })

        let other = Sample.worktree("Project1_Main", project: "project2")
        XCTAssertNotEqual(ContainerSpec.containerName(for: other), name)
        XCTAssertEqual(spec(worktree).containerName, name)
    }

    func testEditorURL() {
        let url = spec(worktree).editorURL
        let components = URLComponents(url: url, resolvingAgainstBaseURL: false)
        XCTAssertEqual(components?.host, "127.0.0.1")
        XCTAssertEqual(components?.port, 51000)
        XCTAssertEqual(components?.path, "/\(spec(worktree).containerName)/")
        XCTAssertEqual(components?.queryItems?.first { $0.name == "tkn" }?.value, "abc")
        XCTAssertEqual(components?.queryItems?.first { $0.name == "folder" }?.value, worktree.path)
    }

    func testEditorOpensThroughTheProxyBelowItsBasePath() {
        let proxied = ContainerSpec(target: worktree, settings: .defaults, hostPort: 51000, token: "abc",
                                    gitIdentity: nil, proxyPort: 47800)
        XCTAssertEqual(proxied.editorURL.port, 47800)
        XCTAssertTrue(values(after: "--env", in: proxied.runArguments).contains("WW_BASE_PATH=\(proxied.basePath)"))
    }
}
