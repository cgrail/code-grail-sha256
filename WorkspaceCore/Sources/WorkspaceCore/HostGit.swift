import Foundation

/// Arguments for git commands that the app runs on the Mac.
/// The containers can write the `.git` folder of a project, so its hooks and its file monitor
/// must not run on the Mac.
public enum HostGit {
    public static let safeOptions = ["-c", "core.hooksPath=/dev/null", "-c", "core.fsmonitor=false"]

    /// `safeOptions` as environment variables, for a shell on the Mac. Each git command in the shell reads them.
    public static var environment: [String] {
        let pairs = stride(from: 1, to: safeOptions.count, by: 2).map { safeOptions[$0].split(separator: "=", maxSplits: 1) }
        return ["GIT_CONFIG_COUNT=\(pairs.count)"] + pairs.enumerated().flatMap { index, pair in
            ["GIT_CONFIG_KEY_\(index)=\(pair[0])", "GIT_CONFIG_VALUE_\(index)=\(pair[1])"]
        }
    }

    /// Arguments that run `command` in the folder `path` with the safe options.
    public static func arguments(in path: String, _ command: [String]) -> [String] {
        ["-C", path] + safeOptions + command
    }
}
