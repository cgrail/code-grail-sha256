import XCTest
@testable import WorkspaceCore

final class ImageFilesTests: XCTestCase {
    func testImageTagHasVersion() {
        XCTAssertEqual(ImageFiles.imageTag, "code-grail:\(ImageFiles.version)")
    }

    func testFilesHaveNoIndentFromTheSwiftSource() {
        for (name, content) in ImageFiles.all {
            XCTAssertFalse(content.hasPrefix(" "), name)
        }
        XCTAssertTrue(ImageFiles.entrypoint.hasPrefix("#!/bin/bash"))
        XCTAssertTrue(ImageFiles.firewall.hasPrefix("#!/bin/bash"))
    }

    func testImageHasVimAndWget() {
        XCTAssertTrue(ImageFiles.containerfile.contains(" vim wget "))
    }

    func testImageHasFishAsShellAndGitLFS() {
        XCTAssertTrue(ImageFiles.containerfile.contains(" git-lfs fish "))
        XCTAssertTrue(ImageFiles.containerfile.contains("--shell /usr/bin/fish dev"))
        XCTAssertTrue(ImageFiles.containerfile.contains("git lfs install --system"))
    }

    func testFishPromptShowsTheFolderNameAndContainer() {
        XCTAssertEqual(ImageFiles.all["fish_prompt.fish"], ImageFiles.fishPrompt)
        XCTAssertTrue(ImageFiles.containerfile.contains("COPY fish_prompt.fish ls.fish /etc/fish/functions/"))
        XCTAssertTrue(ImageFiles.fishPrompt.contains("path basename $PWD"))
        XCTAssertTrue(ImageFiles.fishPrompt.contains(#"echo -n "@container> ""#))
    }

    func testEntrypointSetsTheAIFeaturesInTheMachineSettings() {
        XCTAssertEqual(ImageFiles.all["machine-settings.js"], ImageFiles.machineSettings)
        XCTAssertTrue(ImageFiles.containerfile.contains(" machine-settings.js /usr/local/share/code-grail/"))
        XCTAssertTrue(ImageFiles.entrypoint.contains(#"node /usr/local/share/code-grail/machine-settings.js "${WW_AI_FEATURES:-on}""#))
        XCTAssertTrue(ImageFiles.machineSettings.contains(#"settings["chat.disableAIFeatures"] = true"#))
    }

    func testLsListsOneEntryPerLineWithSizesAndMarks() {
        XCTAssertEqual(ImageFiles.all["ls.fish"], ImageFiles.fishLs)
        XCTAssertTrue(ImageFiles.fishLs.contains("command ls --color=auto -1hF $argv"))
    }

    func testEntrypointAcceptsMacFoldersThatDevCanWrite() {
        XCTAssertTrue(ImageFiles.entrypoint.contains(#"--init-groups test -w "$dir""#))
    }

    func testEntrypointDropsPrivilegesBeforeTheEditorStarts() {
        XCTAssertTrue(ImageFiles.entrypoint.contains("setpriv --reuid=dev"))
        XCTAssertTrue(ImageFiles.entrypoint.contains("--bounding-set=-all"))
        XCTAssertTrue(ImageFiles.entrypoint.contains("CLAUDE_CONFIG_DIR=/data/claude"))
    }

    func testScriptsHaveValidShellSyntax() throws {
        let scripts = [("entrypoint.sh", ImageFiles.entrypoint), ("init-firewall.sh", ImageFiles.firewall),
                       ("git-credential-token.sh", ImageFiles.credentialHelper)]
        for (name, script) in scripts {
            let result = try bash(["-n", "-c", script])
            XCTAssertEqual(result.status, 0, "\(name): \(result.errorOutput)")
        }
    }

    func testCredentialHelperGivesTheTokenOnlyToTheGitHostOverHTTPS() throws {
        let environment = ["WW_GIT_HOST": "github.com", "WW_GIT_TOKEN": "secret"]
        func answer(_ request: String, _ action: String = "get") throws -> String {
            try bash(["-c", ImageFiles.credentialHelper, "git-credential-token", action],
                     input: request, environment: environment).output
        }

        XCTAssertEqual(try answer("protocol=https\nhost=github.com\npath=me/repo.git\n\n"),
                       "username=x-access-token\npassword=secret\n")
        XCTAssertEqual(try answer("protocol=https\nhost=example.com\n\n"), "")
        XCTAssertEqual(try answer("protocol=http\nhost=github.com\n\n"), "")
        XCTAssertEqual(try answer("protocol=https\nhost=github.com\n\n", "store"), "")
    }

    func testEditorServerStartsWithoutWorkspaceTrust() {
        XCTAssertTrue(ImageFiles.containerfile.contains("disable-trust.js"))
        XCTAssertTrue(ImageFiles.entrypoint.contains(
            "NODE_OPTIONS=--require /usr/local/share/code-grail/disable-trust.js"))
        XCTAssertTrue(ImageFiles.disableTrust.contains("--disable-workspace-trust"))
    }

    func testEditorServerInstallsTheKeysOfTheApp() throws {
        XCTAssertTrue(ImageFiles.containerfile.contains("COPY code-grail-keys.json /tmp/keys/extension/package.json"))
        XCTAssertTrue(ImageFiles.containerfile.contains("zip -q -r -X /usr/local/share/code-grail/code-grail-keys.vsix extension"))
        XCTAssertTrue(ImageFiles.entrypoint.contains("--require /usr/local/share/code-grail/install-keys.js"))
        XCTAssertTrue(ImageFiles.installKeys.contains(#""--start-server", "--install-extension""#))
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(ImageFiles.keysExtension.utf8)) as? [String: Any])
        let keys = try XCTUnwrap((json["contributes"] as? [String: Any])?["keybindings"] as? [[String: String]])
        XCTAssertEqual(keys, [["command": "claude-vscode.focus", "args": "keyboardOnly", "key": "ctrl+alt+shift+f19"]])
        XCTAssertEqual(json["version"] as? String, "1.0.1")
        XCTAssertEqual(LocalEditor.keysFiles["install-keys.js"], ImageFiles.installKeys)
        XCTAssertEqual(LocalEditor.nodeOptions(keysFolder: "/a b/keys"), #"--require "/a b/keys/install-keys.js""#)
    }

    func testEditorServesBelowTheBasePathOfTheProxy() {
        XCTAssertTrue(ImageFiles.entrypoint.contains("--server-base-path \"${WW_BASE_PATH:-/}\""))
    }

    func testContainerfileInstallsTheCredentialHelper() {
        XCTAssertTrue(ImageFiles.containerfile.contains(
            "credential.helper /usr/local/share/code-grail/git-credential-token.sh"))
    }

    func testAllowedHostsIncludeClaudeSignIn() {
        let hosts = ImageFiles.allowedHosts.split(separator: "\n").map(String.init)
        XCTAssertTrue(hosts.contains("api.anthropic.com"))
        XCTAssertTrue(hosts.contains("claude.ai"))
    }

    private func bash(_ arguments: [String], input: String = "",
                      environment: [String: String] = [:]) throws -> CommandResult {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/bash")
        process.arguments = arguments
        process.environment = environment
        let stdin = Pipe(), stdout = Pipe(), stderr = Pipe()
        process.standardInput = stdin
        process.standardOutput = stdout
        process.standardError = stderr
        try process.run()
        stdin.fileHandleForWriting.write(Data(input.utf8))
        try stdin.fileHandleForWriting.close()
        process.waitUntilExit()
        return CommandResult(status: process.terminationStatus,
                             output: String(decoding: stdout.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self),
                             errorOutput: String(decoding: stderr.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self))
    }
}
