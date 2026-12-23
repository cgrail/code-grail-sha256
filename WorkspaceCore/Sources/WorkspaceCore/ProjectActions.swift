import Foundation

/// The commands of one build tool of a folder, like the scripts of a `package.json`.
public struct ProjectActionGroup: Equatable, Identifiable, Sendable {
    /// The name of the tool, like `npm`.
    public let tool: String
    /// The subfolder with the project file, or empty for the root.
    public let folder: String
    /// The commands that each project of the tool uses, like `npm install` and `npm start`.
    public let main: [FolderCommand]
    public let others: [FolderCommand]

    init(tool: String, folder: String, main: [String], others: [String]) {
        self.tool = tool
        self.folder = folder
        self.main = main.map { FolderCommand(folder: folder, command: $0) }
        self.others = others.map { FolderCommand(folder: folder, command: $0) }
    }

    public var id: String { title }
    /// For example `npm`, or `ui: npm` for the subfolder `ui`.
    public var title: String { folder.isEmpty ? tool : folder + ": " + tool }
}

/// Finds the commands of a folder in its project files: `package.json`, Python, Maven, Gradle, `Makefile` and Xcode.
public enum ProjectActions {
    /// With more commands, the buttons show only the main commands, and a menu shows all.
    public static let maxButtons = 10
    /// Folders with packages and build results, and a limit for a folder with very many subfolders.
    private static let skippedFolders: Set<String> = ["node_modules", "build", "dist", "out", "target", "vendor", "venv", "Pods"]
    private static let maxSubfolders = 50

    /// The commands of the folder in `path` and of its direct subfolders.
    /// - Parameters:
    ///   - macOS: `false` for a container: Xcode needs macOS.
    ///   - followsLinks: `true` for a group, whose subfolders are links. Else a link could leave the folder.
    ///   - missingTools: the tools of `npxTools` that are not installed. Their commands run with `npx`.
    public static func groups(in path: String, macOS: Bool, followsLinks: Bool = false, missingTools: Set<String> = []) -> [ProjectActionGroup] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: path))?.sorted() ?? []
        let subfolders = names.filter { name in
            guard !name.hasPrefix("."), !skippedFolders.contains(name), !name.contains(where: \.isNewline),
                  // An Xcode project is a folder with a workspace in it.
                  !name.hasSuffix(".xcodeproj"), !name.hasSuffix(".xcworkspace") else { return false }
            let type = (try? FileManager.default.attributesOfItem(atPath: path + "/" + name))?[.type] as? FileAttributeType
            return type == .typeDirectory || (followsLinks && type == .typeSymbolicLink)
        }
        return ([""] + subfolders.prefix(maxSubfolders)).flatMap { groups(in: path, folder: $0, macOS: macOS, missingTools: missingTools) }
    }

    /// The package managers that `npx` of Node.js can run without an install.
    private static let npxTools = ["pnpm", "yarn", "bun"]

    /// The package managers that the Mac does not have, for a folder that runs on the Mac.
    public static func toolsMissingOnMac(isInstalled: (String) -> Bool = FileManager.default.isExecutableFile) -> Set<String> {
        let folders = HostSearchPath.value.split(separator: ":")
        return Set(npxTools.filter { tool in !folders.contains { isInstalled($0 + "/" + tool) } })
    }

    /// The commands for the buttons, and the groups for the menu, which is empty when the buttons show all.
    /// The buttons leave out the commands in `used`, because they have a button already.
    public static func layout(_ groups: [ProjectActionGroup], used: [String]) -> (buttons: [FolderCommand], menu: [ProjectActionGroup]) {
        let all = groups.flatMap { $0.main + $0.others }
        let fits = all.count <= maxButtons
        let buttons = (fits ? all : Array(groups.flatMap(\.main).prefix(maxButtons))).filter { !used.contains($0.line) }
        return (buttons, fits ? [] : groups)
    }

    private static func groups(in root: String, folder: String, macOS: Bool, missingTools: Set<String>) -> [ProjectActionGroup] {
        let path = folder.isEmpty ? root : root + "/" + folder
        let names = Set((try? FileManager.default.contentsOfDirectory(atPath: path)) ?? [])
        let read = { (name: String) in names.contains(name) ? ProjectFile.read(path + "/" + name) : nil }
        let found = [node(names, read, missingTools), python(names, read), maven(names, read), gradle(names, read), make(names, read), macOS ? xcode(names, path) : nil]
        return found.compactMap { $0 }.map { ProjectActionGroup(tool: $0.tool, folder: folder, main: $0.main, others: $0.others) }
    }

    private typealias Commands = (tool: String, main: [String], others: [String])

    private static func node(_ names: Set<String>, _ read: (String) -> String?, _ missingTools: Set<String>) -> Commands? {
        guard let package = ProjectFile.object(read("package.json")) else { return nil }
        let locks = [("pnpm-lock.yaml", "pnpm"), ("yarn.lock", "yarn"), ("bun.lock", "bun"), ("bun.lockb", "bun")]
        let named = (package["packageManager"] as? String)?.split(separator: "@").first.map(String.init)
        let tool = named.flatMap { ["npm", "pnpm", "yarn", "bun"].contains($0) ? $0 : nil }
            ?? locks.first { names.contains($0.0) }?.1 ?? "npm"
        // A line break in a name would run the text after it.
        let scripts = ((package["scripts"] as? [String: Any]) ?? [:]).keys.filter { !$0.contains(where: \.isNewline) }.sorted()
        let main = ["start", "dev", "test"].filter(scripts.contains)
        let command = missingTools.contains(tool) ? "npx " + tool : tool
        let run = { (script: String) in script == "start" ? command + " start" : command + " run " + TerminalCommand.quoted(script) }
        return (tool, [command + " install"] + main.map(run), scripts.filter { !main.contains($0) }.map(run))
    }

    private static func python(_ names: Set<String>, _ read: (String) -> String?) -> Commands? {
        guard !names.isDisjoint(with: ["pyproject.toml", "requirements.txt", "manage.py"]) else { return nil }
        let install: String?, python: String
        if names.contains("uv.lock") {
            (install, python) = ("uv sync", "uv run python")
        } else if names.contains("poetry.lock") {
            (install, python) = ("poetry install", "poetry run python")
        } else if names.contains("requirements.txt") || read("pyproject.toml")?.contains("[build-system]") == true {
            let packages = names.contains("requirements.txt") ? "-r requirements.txt" : "-e ."
            (install, python) = ("python3 -m venv .venv && .venv/bin/pip install " + packages, ".venv/bin/python")
        } else {
            (install, python) = (nil, "python3")
        }
        let isDjango = names.contains("manage.py")
        let start = isDjango ? "manage.py runserver" : ["main.py", "app.py"].first(where: names.contains)
        let hasTests = !names.isDisjoint(with: ["tests", "test", "pytest.ini", "conftest.py"])
        let test = isDjango ? "manage.py test" : hasTests ? "-m pytest" : nil
        return ("Python", [install].compactMap { $0 } + [start, test].compactMap { $0 }.map { python + " " + $0 },
                isDjango ? ["makemigrations", "migrate", "createsuperuser", "shell"].map { python + " manage.py " + $0 } : [])
    }

    private static func maven(_ names: Set<String>, _ read: (String) -> String?) -> Commands? {
        guard let pom = read("pom.xml") else { return nil }
        let tool = names.contains("mvnw") ? "./mvnw " : "mvn "
        let run = pom.contains("spring-boot-maven-plugin") ? ["spring-boot:run"] : pom.contains("quarkus-maven-plugin") ? ["quarkus:dev"] : []
        return ("Maven", (["install"] + run + ["test"]).map { tool + $0 },
                ["clean", "clean install", "compile", "package", "verify", "dependency:tree"].map { tool + $0 })
    }

    private static func gradle(_ names: Set<String>, _ read: (String) -> String?) -> Commands? {
        guard let build = read("build.gradle") ?? read("build.gradle.kts") else { return nil }
        let tool = names.contains("gradlew") ? "./gradlew " : "gradle "
        let run = build.contains("org.springframework.boot") ? ["bootRun"] : build.contains("application") ? ["run"] : []
        return ("Gradle", (["build"] + run + ["test"]).map { tool + $0 },
                ["clean", "assemble", "check", "dependencies", "tasks"].map { tool + $0 })
    }

    /// The targets of the makefile that `make` reads. One without targets is a part of another makefile, like in the Linux kernel.
    private static func make(_ names: Set<String>, _ read: (String) -> String?) -> Commands? {
        guard let file = ["GNUmakefile", "makefile", "Makefile"].first(where: names.contains), let text = read(file) else { return nil }
        let targets = MakeTargets.names(in: text)
        guard !targets.isEmpty else { return nil }
        let main = ["run", "start", "dev", "test"].filter(targets.contains)
        let run = { (target: String) in "make " + TerminalCommand.quoted(target) }
        // A project like the Linux kernel stops without `.config`. `defconfig` makes it with the standard options.
        let first = names.contains("Kconfig") && !names.contains(".config") ? "make defconfig" : "make"
        return ("Make", [first] + main.map(run), targets.filter { !main.contains($0) }.map(run))
    }

    /// The commands for each shared scheme. A project without one has a scheme with its own name.
    private static func xcode(_ names: Set<String>, _ path: String) -> Commands? {
        let projects = names.filter { !$0.contains(where: \.isNewline) }.sorted()
        guard let file = projects.first(where: { $0.hasSuffix(".xcworkspace") })
                ?? projects.first(where: { $0.hasSuffix(".xcodeproj") }) else { return nil }
        let schemes = projects.filter { $0.hasSuffix(".xcodeproj") || $0 == file }.flatMap { project in
            (try? FileManager.default.contentsOfDirectory(atPath: path + "/" + project + "/xcshareddata/xcschemes")) ?? []
        }
        .filter { $0.hasSuffix(".xcscheme") && !$0.contains(where: \.isNewline) }
        .map { ($0 as NSString).deletingPathExtension }.sorted()
        let name = (file as NSString).deletingPathExtension
        let start = "xcodebuild " + (file.hasSuffix(".xcworkspace") ? "-workspace " : "-project ") + TerminalCommand.quoted(file)
        let commands = (schemes.isEmpty ? [name] : schemes).map { scheme in
            ["build", "test", "clean"].map { start + " -scheme " + TerminalCommand.quoted(scheme) + " " + $0 }
        }
        return ("Xcode", Array(commands[0].prefix(2)),
                [commands[0][2]] + commands.dropFirst().flatMap { $0 } + [start + " -list", "open " + TerminalCommand.quoted(file)])
    }
}
