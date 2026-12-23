import Foundation

/// A tool that the app installs in the image of a container, in the version of the project.
public enum DevTool: String, CaseIterable, Identifiable, Sendable {
    // pnpm runs on the Node.js before it, and Maven and Gradle on the Java.
    case node, pnpm, python, java, maven, gradle, make

    /// The major version of Node.js in each image. See the `Containerfile`.
    static let imageNode = 22

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .node: "Node.js"
        case .pnpm: "pnpm"
        case .python: "Python"
        case .java: "Java"
        case .maven: "Maven"
        case .gradle: "Gradle"
        case .make: "Make"
        }
    }

    /// The only version of `make`: the one of the Linux system.
    static let systemVersion = "system"

    /// The text for `version` in **Tools**.
    public func title(version: String) -> String {
        self == .make ? "make, gcc and g++" : version
    }

    /// What a container has without an install.
    public var builtIn: String {
        switch self {
        case .node: "Built in (\(Self.imageNode))"
        case .python: "Built in"
        case .pnpm, .java, .maven, .gradle, .make: "None"
        }
    }

    /// The versions that the user can pick. A version file of the project can ask for each other version.
    /// shortcut: a fixed list from December 2026, add new major versions when they come out.
    public var versions: [String] {
        switch self {
        case .node: ["26", "24", "20", "18"]
        case .pnpm: ["10", "9", "8"]
        case .python: ["3.14", "3.13", "3.12", "3.11", "3.10"]
        case .java: ["25", "21", "17", "11", "8"]
        case .maven: ["3"]
        case .gradle: ["9", "8", "7"]
        case .make: [Self.systemVersion]
        }
    }
}

/// A version of a tool, and the file of the project that asks for it.
public struct ToolVersion: Equatable, Sendable {
    public let tool: DevTool
    public let version: String
    /// For example `.nvmrc`. `nil` when the user picked the version.
    public let source: String?

    /// `nil` for a version with other characters than digits and dots: it goes into a command of the image build.
    init?(_ tool: DevTool, _ version: String, source: String? = nil) {
        guard tool == .make ? version == DevTool.systemVersion
                : version.range(of: #"^[0-9]{1,4}(\.[0-9]{1,4}){0,3}$"#, options: .regularExpression) != nil else { return nil }
        self.tool = tool
        self.version = version
        self.source = source
    }

    /// The name for the install script.
    var installName: String {
        switch tool {
        case .node, .python, .maven, .gradle: tool.rawValue + "@" + version
        case .pnpm: "npm:pnpm@" + version
        case .java: "java@temurin-" + version
        case .make: tool.rawValue
        }
    }
}

/// Finds the versions of the tools in the files of a project.
public enum ToolDetection {
    /// The names of the long-term versions of Node.js in `.nvmrc`, like `lts/iron`.
    private static let nodeNames = ["fermium": "14", "gallium": "16", "hydrogen": "18", "iron": "20", "jod": "22", "krypton": "24"]

    public static func versions(in folder: String, read: (String) -> String? = ProjectFile.read,
                                readStart: (String) -> String? = ProjectFile.readStart) -> [ToolVersion] {
        func file(_ name: String) -> String? { read(folder + "/" + name) }
        let package = ProjectFile.object(file("package.json"))
        let java = java(file)
        return [node(file, package), pnpm(package, lock: readStart(folder + "/pnpm-lock.yaml")), python(file), java, maven(file), gradle(file, java: java), make(file)].compactMap { $0 }
    }

    private static func node(_ file: (String) -> String?, _ package: [String: Any]?) -> ToolVersion? {
        for name in [".nvmrc", ".node-version"] {
            guard let line = file(name).flatMap(firstLine) else { continue }
            let version = line.hasPrefix("lts/") ? nodeNames[String(line.dropFirst(4)).lowercased()] ?? "" : without("v", line)
            return version == String(DevTool.imageNode) ? nil : ToolVersion(.node, version, source: name)
        }
        if let version = (package?["volta"] as? [String: Any])?["node"] as? String {
            return ToolVersion(.node, version, source: "package.json")
        }
        guard let range = (package?["engines"] as? [String: Any])?["node"] as? String else { return nil }
        return nodeVersion(range: range).flatMap { ToolVersion(.node, $0, source: "package.json") }
    }

    /// The version for a range of `engines`, like `^20.1` or `>=24`. `nil` when the Node.js of the image is in the range.
    static func nodeVersion(range: String) -> String? {
        let exact = without("v", range.trimmingCharacters(in: .whitespaces))
        if exact.range(of: #"^\d+\.\d+\.\d+$"#, options: .regularExpression) != nil { return exact }
        // Only the start of each version: `18` of `>=18.17.0`.
        let majors = range.split { !($0.isNumber || $0 == "." || $0 == "x" || $0 == "*") }
            .compactMap { $0.split(separator: ".").first.flatMap { Int($0) } }
        guard let first = majors.first, !majors.contains(DevTool.imageNode) else { return nil }
        if range.contains(">"), !range.contains("<"), first < DevTool.imageNode { return nil }
        return String(first)
    }

    /// `packageManager` of `package.json`, like `pnpm@9.1.0+sha512.…`. Without it, the version that wrote the lock file.
    private static func pnpm(_ package: [String: Any]?, lock: String?) -> ToolVersion? {
        guard let manager = package?["packageManager"] as? String else {
            guard let lock else { return nil }
            // Version 9 and newer all write the format 9.
            let format = ProjectFile.match(#"lockfileVersion:\s*'?(\d+)"#, in: lock)
            return ToolVersion(.pnpm, format == "5" ? "7" : format == "6" ? "8" : "10", source: "pnpm-lock.yaml")
        }
        guard manager.hasPrefix("pnpm@") else { return nil }
        let version = manager.dropFirst("pnpm@".count).prefix { $0 != "+" }
        return ToolVersion(.pnpm, String(version), source: "package.json")
    }

    private static func python(_ file: (String) -> String?) -> ToolVersion? {
        if let version = file(".python-version").flatMap(firstLine) {
            return ToolVersion(.python, version, source: ".python-version")
        }
        let pattern = #"(?m)^\s*(?:requires-python|python)\s*=\s*"[^"]*?(?:>=|~=|==|\^|~)\s*(\d+\.\d+)"#
        return file("pyproject.toml").flatMap { ProjectFile.match(pattern, in: $0) }
            .flatMap { ToolVersion(.python, $0, source: "pyproject.toml") }
    }

    /// Only the major version: a build asks for a language level, and each newer update of it works.
    private static func java(_ file: (String) -> String?) -> ToolVersion? {
        let gradle = #"(?:JavaLanguageVersion\.of|jvmToolchain)\(\s*(\d+)"#
        let sources = [(".java-version", #"(?:^|-)(\d+(?:\.\d+)?)"#), (".sdkmanrc", #"(?m)^\s*java\s*=\s*(\d+(?:\.\d+)?)"#),
                       ("pom.xml", #"<(?:maven\.compiler\.release|java\.version|maven\.compiler\.source|release)>\s*(\d+(?:\.\d+)?)"#),
                       ("build.gradle", gradle), ("build.gradle.kts", gradle)]
        for (name, pattern) in sources {
            guard let version = file(name).flatMap({ ProjectFile.match(pattern, in: $0) }) else { continue }
            // Java 8 has the old name 1.8.
            let parts = without("1.", version).split(separator: ".")
            return parts.first.flatMap { ToolVersion(.java, String($0), source: name) }
        }
        // The build needs a Java, also when its file names no version.
        return ["pom.xml", "build.gradle", "build.gradle.kts"].first { file($0) != nil }.flatMap { ToolVersion(.java, "21", source: $0) }
    }

    /// Only without the wrapper `mvnw`, which gets its own Maven.
    private static func maven(_ file: (String) -> String?) -> ToolVersion? {
        file("pom.xml") != nil && file("mvnw") == nil ? ToolVersion(.maven, "3", source: "pom.xml") : nil
    }

    /// Only without the wrapper `gradlew`. Gradle 9 needs Java 17.
    private static func gradle(_ file: (String) -> String?, java: ToolVersion?) -> ToolVersion? {
        guard file("gradlew") == nil, let source = ["build.gradle", "build.gradle.kts"].first(where: { file($0) != nil }) else { return nil }
        let isOld = java.flatMap { Int($0.version) }.map { $0 < 17 } ?? false
        return ToolVersion(.gradle, isOld ? "8" : "9", source: source)
    }

    private static func make(_ file: (String) -> String?) -> ToolVersion? {
        ["Makefile", "makefile", "GNUmakefile"].first { file($0) != nil }.flatMap { ToolVersion(.make, DevTool.systemVersion, source: $0) }
    }

    private static func firstLine(_ text: String) -> String? {
        text.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }
            .first { !$0.isEmpty && !$0.hasPrefix("#") }
    }

    private static func without(_ prefix: String, _ text: String) -> String {
        text.hasPrefix(prefix) ? String(text.dropFirst(prefix.count)) : text
    }
}

extension AppSettings {
    /// The saved choice for a container without an own install of the tool.
    public static let builtInTool = "none"

    /// The version that the user picked for the containers of the project, `builtInTool`, or `nil` for the version of the project files.
    public func toolChoice(_ tool: DevTool, projectPath: String) -> String? { toolVersions[projectPath]?[tool.rawValue] }

    public mutating func setToolChoice(_ choice: String?, for tool: DevTool, projectPath: String) {
        var tools = toolVersions[projectPath] ?? [:]
        tools[tool.rawValue] = choice
        toolVersions[projectPath] = tools.isEmpty ? nil : tools
    }

    /// The image of the containers of the project. `detected` are the versions in the files of the folder.
    public func containerImage(projectPath: String, detected: [ToolVersion]) -> ContainerImage {
        ContainerImage(system: linuxSystem(projectPath: projectPath), tools: tools(projectPath: projectPath, detected: detected))
    }

    /// The tools that the containers of the project have, for example "Node.js 22, Python, Java 21, Maven 3".
    public func toolSummary(projectPath: String, detected: [ToolVersion]) -> String {
        let installed = tools(projectPath: projectPath, detected: detected)
        return DevTool.allCases.compactMap { tool in
            if let version = installed.first(where: { $0.tool == tool })?.version {
                return tool == .make ? tool.title : tool.title + " " + version
            }
            switch tool {
            case .node: return tool.title + " \(DevTool.imageNode)"
            case .python: return tool.title
            case .pnpm, .java, .maven, .gradle, .make: return nil
            }
        }.joined(separator: ", ")
    }

    private func tools(projectPath: String, detected: [ToolVersion]) -> [ToolVersion] {
        DevTool.allCases.compactMap { tool in
            guard let choice = toolChoice(tool, projectPath: projectPath) else { return detected.first { $0.tool == tool } }
            return ToolVersion(tool, choice)
        }
    }
}
