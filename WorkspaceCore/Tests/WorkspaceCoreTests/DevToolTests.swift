import XCTest
@testable import WorkspaceCore

final class DevToolTests: XCTestCase {
    private func found(_ files: [String: String]) -> [String] {
        let read = { (path: String) in files[String(path.dropFirst("/p/".count))] }
        return ToolDetection.versions(in: "/p", read: read, readStart: read)
            .map { "\($0.installName) \($0.source ?? "")" }
    }

    func testVersionFilesOfNode() {
        XCTAssertEqual(found([".nvmrc": "v20.11.1\n", "package.json": #"{"engines":{"node":"18"}}"#]), ["node@20.11.1 .nvmrc"])
        XCTAssertEqual(found([".nvmrc": "lts/iron"]), ["node@20 .nvmrc"])
        XCTAssertEqual(found([".node-version": "# comment\n24"]), ["node@24 .node-version"])
        XCTAssertEqual(found([".nvmrc": "22"]), [], "the image has this version")
        XCTAssertEqual(found([".nvmrc": "lts/*"]), [])
        XCTAssertEqual(found(["package.json": #"{"volta":{"node":"18.20.0"}}"#]), ["node@18.20.0 package.json"])
    }

    func testARangeInstallsNodeOnlyWhenTheImageHasNoVersionInIt() {
        let ranges = ["^20.1": "20", "20.x": "20", ">=24": "24", ">=18 <21": "18", "20.11.1": "20.11.1",
                      ">=18": nil, ">=18.17.0": nil, "^20 || ^22": nil, "22": nil, "*": nil]
        for (range, version) in ranges { XCTAssertEqual(ToolDetection.nodeVersion(range: range), version, range) }
        XCTAssertEqual(found(["package.json": #"{"engines":{"node":"^20.1"}}"#]), ["node@20 package.json"])
    }

    func testTheLockFileOfPnpmInstallsPnpm() {
        for (format, version) in ["'9.0'": "10", "'6.0'": "8", "5.4": "7"] {
            XCTAssertEqual(found(["package.json": "{}", "pnpm-lock.yaml": "lockfileVersion: \(format)\n"]), ["npm:pnpm@\(version) pnpm-lock.yaml"])
        }
        XCTAssertEqual(found(["package.json": #"{"packageManager":"yarn@4.1.0"}"#, "pnpm-lock.yaml": ""]), [])
    }

    func testReadsTheStartOfALongLockFileButNoLink() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let lock = folder.appendingPathComponent("pnpm-lock.yaml"), link = folder.appendingPathComponent("link")
        try ("lockfileVersion: '6.0'\n" + String(repeating: "x", count: ProjectFile.maxBytes)).write(to: lock, atomically: true, encoding: .utf8)
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: lock)
        XCTAssertEqual(ToolDetection.versions(in: folder.path).map(\.installName), ["npm:pnpm@8"])
        XCTAssertNil(ProjectFile.readStart(link.path))
    }

    func testVersionsOfPnpmPythonAndJava() {
        XCTAssertEqual(found(["package.json": #"{"packageManager":"pnpm@9.1.0+sha512.abc"}"#]), ["npm:pnpm@9.1.0 package.json"])
        XCTAssertEqual(found(["package.json": #"{"packageManager":"yarn@4.1.0"}"#]), [])
        XCTAssertEqual(found([".python-version": "3.12.4\n"]), ["python@3.12.4 .python-version"])
        XCTAssertEqual(found(["pyproject.toml": "[project]\nrequires-python = \"<3.14,>=3.11\"\n"]), ["python@3.11 pyproject.toml"])
        XCTAssertEqual(found([".java-version": "temurin-21.0.2+13"]), ["java@temurin-21 .java-version"])
        XCTAssertEqual(found([".sdkmanrc": "java=17.0.9-tem"]), ["java@temurin-17 .sdkmanrc"])
        XCTAssertEqual(found(["pom.xml": "<properties><java.version>1.8</java.version></properties>"]), ["java@temurin-8 pom.xml", "maven@3 pom.xml"])
        XCTAssertEqual(found(["build.gradle.kts": "java { toolchain { languageVersion = JavaLanguageVersion.of(21) } }"]),
                       ["java@temurin-21 build.gradle.kts", "gradle@9 build.gradle.kts"])
    }

    func testMavenAndGradleComeOnlyWithoutTheirWrapper() {
        XCTAssertEqual(found(["pom.xml": "<project/>"]), ["java@temurin-21 pom.xml", "maven@3 pom.xml"])
        XCTAssertEqual(found(["pom.xml": "<project/>", "mvnw": "#!/bin/sh"]), ["java@temurin-21 pom.xml"])
        XCTAssertEqual(found(["build.gradle": "", "gradlew": "#!/bin/sh"]), ["java@temurin-21 build.gradle"])
        XCTAssertEqual(found(["build.gradle": "", ".java-version": "11"]), ["java@temurin-11 .java-version", "gradle@8 build.gradle"])
    }

    func testMakeAndTheCompilerComeOnlyWithAMakefile() throws {
        XCTAssertEqual(found(["Makefile": "all:"]), ["make Makefile"])
        XCTAssertEqual(found(["package.json": "{}", "main.c": ""]), [])
        XCTAssertFalse(ImageFiles.containerfile.contains("build-essential"))
        let settings = try JSONDecoder().decode(AppSettings.self, from: Data("{}".utf8))
        let detected = ToolDetection.versions(in: "/p", read: { $0 == "/p/pom.xml" || $0 == "/p/Makefile" ? "" : nil })
        let image = settings.containerImage(projectPath: "/p", detected: detected)
        XCTAssertTrue(image.buildArguments.contains("TOOLS=java@temurin-21 maven@3 make"))
        XCTAssertEqual(image.tag, ContainerImage.standard.tag + "-java-temurin-21-maven-3-make")
        XCTAssertNil(ToolVersion(.make, "4"))
        XCTAssertEqual(DevTool.make.title(version: "system"), "make, gcc and g++")
        XCTAssertEqual(DevTool.node.title(version: "20"), "20")
    }

    func testAVersionCannotCarryACommand() {
        XCTAssertEqual(found([".nvmrc": "20; rm -rf /", ".python-version": "$(id)"]), [])
        XCTAssertEqual(found(["package.json": #"{"packageManager":"pnpm@9 && id"}"#]), [])
    }

    func testAChoiceOfTheUserReplacesTheVersionOfTheProjectFiles() throws {
        var settings = try JSONDecoder().decode(AppSettings.self, from: Data("{}".utf8))
        let detected = try [XCTUnwrap(ToolVersion(.node, "20")), XCTUnwrap(ToolVersion(.pnpm, "9"))]
        func image() -> ContainerImage { settings.containerImage(projectPath: "/p", detected: detected) }
        XCTAssertEqual(image().tag, ContainerImage.standard.tag + "-node-20-npm-pnpm-9")
        XCTAssertTrue(image().buildArguments.contains("TOOLS=node@20 npm:pnpm@9"))
        settings.setToolChoice(AppSettings.builtInTool, for: .node, projectPath: "/p")
        settings.setToolChoice("21", for: .java, projectPath: "/p")
        XCTAssertEqual(image().tag, ContainerImage.standard.tag + "-npm-pnpm-9-java-temurin-21")
        settings.setToolChoice(nil, for: .node, projectPath: "/p")
        settings.setToolChoice(nil, for: .java, projectPath: "/p")
        XCTAssertEqual(settings.toolVersions, [:])
    }

    func testTheSummaryNamesOnlyTheToolsThatAContainerHas() throws {
        var settings = try JSONDecoder().decode(AppSettings.self, from: Data("{}".utf8))
        XCTAssertEqual(settings.toolSummary(projectPath: "/p", detected: []), "Node.js 22, Python")
        let detected = try [XCTUnwrap(ToolVersion(.java, "21")), XCTUnwrap(ToolVersion(.make, DevTool.systemVersion))]
        settings.setToolChoice("24", for: .node, projectPath: "/p")
        XCTAssertEqual(settings.toolSummary(projectPath: "/p", detected: detected), "Node.js 24, Python, Java 21, Make")
        settings.setToolChoice(AppSettings.builtInTool, for: .java, projectPath: "/p")
        XCTAssertEqual(settings.toolSummary(projectPath: "/p", detected: detected), "Node.js 24, Python, Make")
    }

    func testEachToolHasAName() {
        XCTAssertEqual(DevTool.allCases.map(\.title), ["Node.js", "pnpm", "Python", "Java", "Maven", "Gradle", "Make"])
        XCTAssertEqual(DevTool.allCases.map(\.builtIn), ["Built in (22)", "None", "Built in", "None", "None", "None", "None"])
        for tool in DevTool.allCases {
            XCTAssertEqual(tool.id, tool.rawValue)
            XCTAssertTrue(tool.versions.allSatisfy { ToolVersion(tool, $0) != nil })
        }
        XCTAssertTrue(ImageFiles.containerfile.contains("FROM node:\(DevTool.imageNode)-"))
    }

    func testOnlyNormalFilesAreRead() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appendingPathComponent(".nvmrc")
        try "20".write(to: file, atomically: true, encoding: .utf8)
        let link = folder.appendingPathComponent("link")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: file)
        XCTAssertEqual(ProjectFile.read(file.path), "20")
        XCTAssertNil(ProjectFile.read(link.path))
        XCTAssertNil(ProjectFile.read(folder.path))
    }
}
