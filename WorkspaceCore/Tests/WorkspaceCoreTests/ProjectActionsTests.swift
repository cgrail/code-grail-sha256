import XCTest
@testable import WorkspaceCore

final class ProjectActionsTests: XCTestCase {
    private var root: URL!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDown() { try? FileManager.default.removeItem(at: root) }

    private func write(_ files: [String: String]) throws {
        for (name, text) in files {
            let url = root.appendingPathComponent(name)
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try text.write(to: url, atomically: true, encoding: .utf8)
        }
    }

    private func groups(macOS: Bool = false, followsLinks: Bool = false) -> [ProjectActionGroup] {
        ProjectActions.groups(in: root.path, macOS: macOS, followsLinks: followsLinks)
    }

    private func onlyGroup(macOS: Bool = false) throws -> (tool: String, main: [String], others: [String]) {
        let groups = groups(macOS: macOS)
        XCTAssertEqual(groups.count, 1)
        let group = try XCTUnwrap(groups.first)
        return (group.tool, group.main.map(\.command), group.others.map(\.command))
    }

    func testScriptsOfPackageJSONWithTheMainOnesFirst() throws {
        try write(["package.json": #"{"scripts":{"test":"x","lint fix":"x","start":"x","build:prod":"x","dev":"x","bad\nid":"x"}}"#])
        let npm = try onlyGroup()
        XCTAssertEqual(npm.main, ["npm install", "npm start", "npm run dev", "npm run test"])
        XCTAssertEqual(npm.others, ["npm run build:prod", "npm run 'lint fix'"])
    }

    func testThePackageManagerComesFromPackageJSONOrTheLockFile() throws {
        try write(["package.json": "{}", "pnpm-lock.yaml": ""])
        XCTAssertEqual(try onlyGroup().main, ["pnpm install"])
        try write(["package.json": #"{"packageManager":"yarn@4.1.0"}"#])
        XCTAssertEqual(try onlyGroup().main, ["yarn install"])
        try write(["package.json": #"{"packageManager":"rm -rf@1"}"#])
        XCTAssertEqual(try onlyGroup().main, ["pnpm install"])
    }

    func testAMissingPackageManagerRunsWithNpx() throws {
        XCTAssertEqual(ProjectActions.toolsMissingOnMac { $0 == "/opt/homebrew/bin/yarn" }, ["pnpm", "bun"])
        try write(["package.json": #"{"scripts":{"start":"x","build":"x"}}"#, "pnpm-lock.yaml": ""])
        let group = try XCTUnwrap(ProjectActions.groups(in: root.path, macOS: true, missingTools: ["pnpm"]).first)
        XCTAssertEqual((group.main + group.others).map(\.command), ["npx pnpm install", "npx pnpm start", "npx pnpm run build"])
    }

    func testSubfoldersHaveTheirOwnCommands() throws {
        try write(["ui/package.json": #"{"scripts":{"start":"x"}}"#, "server/pom.xml": "<project/>",
                   "node_modules/package.json": "{}", ".hidden/package.json": "{}"])
        XCTAssertEqual(groups().map(\.id), ["server: Maven", "ui: npm"])
        XCTAssertEqual(groups()[1].main.map(\.line), ["cd ui && npm install", "cd ui && npm start"])
    }

    func testOnlyAGroupFollowsLinks() throws {
        try write(["real/package.json": "{}"])
        let link = root.appendingPathComponent("zlink")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: root.appendingPathComponent("real"))
        XCTAssertEqual(groups().map(\.folder), ["real"])
        XCTAssertEqual(groups(followsLinks: true).map(\.folder), ["real", "zlink"])
    }

    func testPython() throws {
        try write(["requirements.txt": "", "main.py": "", "tests/test_a.py": ""])
        XCTAssertEqual(try onlyGroup().main, ["python3 -m venv .venv && .venv/bin/pip install -r requirements.txt",
                                              ".venv/bin/python main.py", ".venv/bin/python -m pytest"])
        try write(["poetry.lock": "", "manage.py": ""])
        XCTAssertEqual(try onlyGroup().main, ["poetry install", "poetry run python manage.py runserver", "poetry run python manage.py test"])
        XCTAssertTrue(try onlyGroup().others.contains("poetry run python manage.py migrate"))
        try write(["uv.lock": ""])
        XCTAssertEqual(try onlyGroup().main.first, "uv sync")
    }

    func testAPythonProjectWithoutPackagesHasNoInstall() throws {
        try write(["pyproject.toml": "[tool.ruff]", "app.py": ""])
        XCTAssertEqual(try onlyGroup().main, ["python3 app.py"])
        try write(["pyproject.toml": "[build-system]"])
        XCTAssertEqual(try onlyGroup().main.first, "python3 -m venv .venv && .venv/bin/pip install -e .")
    }

    func testMavenAndGradleUseTheirWrapper() throws {
        try write(["pom.xml": "<artifactId>spring-boot-maven-plugin</artifactId>"])
        XCTAssertEqual(try onlyGroup().main, ["mvn install", "mvn spring-boot:run", "mvn test"])
        try FileManager.default.removeItem(at: root.appendingPathComponent("pom.xml"))
        try write(["build.gradle.kts": "plugins { application }", "gradlew": ""])
        XCTAssertEqual(try onlyGroup().main, ["./gradlew build", "./gradlew run", "./gradlew test"])
    }

    func testTheTargetsOfAMakefile() throws {
        try write(["Makefile": """
            CC := gcc
            URL = http://example.org
            OUT ::= out
            .PHONY: all clean docs/html \\
              test
            all: app
            app: main.o util.o
            \t$(CC) -o app main.o
            \techo note: done
            main.o: main.c
            %.o: %.c
            $(OUT)/x: y
            _internal: z
            -rf: z
            docs/html:
            test clean: all
            test: export A = 1
            """, "lib/Makefile": "obj-y += a.o\n"])
        let make = try onlyGroup()
        XCTAssertEqual(make.tool, "Make")
        XCTAssertEqual(make.main, ["make", "make test"])
        XCTAssertEqual(make.others, ["make all", "make app", "make docs/html", "make clean"])
    }

    func testAProjectWithKconfigNeedsItsConfigurationFirst() throws {
        try write(["Makefile": "all:\n", "Kconfig": ""])
        XCTAssertEqual(try onlyGroup().main, ["make defconfig"])
        try write([".config": ""])
        XCTAssertEqual(try onlyGroup().main, ["make"])
    }

    func testXcodeOnlyOnMacOS() throws {
        try write(["My App.xcodeproj/project.pbxproj": ""])
        XCTAssertEqual(groups(), [])
        XCTAssertEqual(try onlyGroup(macOS: true).main, ["xcodebuild -project 'My App.xcodeproj' -scheme 'My App' build",
                                                          "xcodebuild -project 'My App.xcodeproj' -scheme 'My App' test"])
        try write(["My App.xcodeproj/xcshareddata/xcschemes/Two.xcscheme": "", "My App.xcodeproj/xcshareddata/xcschemes/One.xcscheme": ""])
        let xcode = try onlyGroup(macOS: true)
        XCTAssertEqual(xcode.main.first, "xcodebuild -project 'My App.xcodeproj' -scheme One build")
        XCTAssertTrue(xcode.others.contains("xcodebuild -project 'My App.xcodeproj' -scheme Two test"))
        XCTAssertEqual(xcode.others.last, "open 'My App.xcodeproj'")
    }

    func testTheWorkspaceInAnXcodeProjectIsNoSubfolderProject() throws {
        try write(["App.xcodeproj/project.xcworkspace/contents.xcworkspacedata": ""])
        XCTAssertEqual(groups(macOS: true).map(\.folder), [""])
    }

    func testMoreThanTenCommandsGoIntoTheMenu() {
        func group(_ others: Int) -> ProjectActionGroup {
            ProjectActionGroup(tool: "npm", folder: "", main: ["npm install", "npm start"], others: (0..<others).map { "npm run s\($0)" })
        }
        let small = ProjectActions.layout([group(8)], used: ["npm start"])
        XCTAssertEqual(small.buttons.count, 9, "npm start has a button already")
        XCTAssertEqual(small.menu, [])
        let big = ProjectActions.layout([group(9)], used: ["npm start"])
        XCTAssertEqual(big.buttons.map(\.command), ["npm install"])
        XCTAssertEqual(big.menu, [group(9)])
    }
}
