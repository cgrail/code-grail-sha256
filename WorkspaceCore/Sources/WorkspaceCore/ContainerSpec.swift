import Foundation

/// Git author data that the container gets as environment variables.
public struct GitIdentity: Equatable, Sendable {
    public let name: String
    public let email: String

    public init(name: String, email: String) {
        self.name = name
        self.email = email
    }
}

/// Everything that `container run` needs for one editor.
public struct ContainerSpec: Equatable, Sendable {
    public static let namePrefix = "ww-"
    public static let editorPort = 8000

    public let target: EditorTarget
    public let settings: AppSettings
    public let hostPort: Int
    public let token: String
    public let gitIdentity: GitIdentity?
    /// Token for pushes from the container. The agent in the container can read it.
    public let gitToken: String?
    /// Claude Code settings, skills and plugins of the Mac, or `nil` for none.
    public let hostClaude: HostClaude?
    /// The port of the `EditorProxy`, or `nil` to open the editor without the proxy.
    public let proxyPort: Int?
    /// Folders on the Mac that all containers share, for example the Claude Code sign-in.
    public let sharedFolders: SharedFolders
    /// Ports of servers in the container that the Mac can reach.
    public let ports: [PortForward]

    public init(target: EditorTarget, settings: AppSettings, hostPort: Int, token: String,
                gitIdentity: GitIdentity?, gitToken: String? = nil, hostClaude: HostClaude? = nil,
                proxyPort: Int? = nil, sharedFolders: SharedFolders = .standard, ports: [PortForward] = []) {
        self.target = target
        self.settings = settings
        self.hostPort = hostPort
        self.token = token
        self.gitIdentity = gitIdentity
        self.gitToken = gitToken
        self.hostClaude = hostClaude
        self.proxyPort = proxyPort
        self.sharedFolders = sharedFolders
        self.ports = ports
    }

    /// A stable container name for the target, for example `ww-project1-main-3f9a01`.
    public static func containerName(for target: EditorTarget) -> String {
        let safe = String(target.name.lowercased().map { $0.isLetter || $0.isNumber ? $0 : "-" }.prefix(40))
        return namePrefix + safe + "-" + shortHash(target.path)
    }

    /// Volume with the editor data of one target: open files, layout, terminal history.
    public static func dataVolumeName(for target: EditorTarget) -> String {
        containerName(for: target) + "-data"
    }

    public var containerName: String { Self.containerName(for: target) }

    /// The editor serves its pages below this path. The `EditorProxy` uses it to find the editor.
    public var basePath: String { "/" + containerName }

    /// Folders from the Mac, mounted at the same path in the container.
    /// A worktree needs the `.git` folder of its project, because its `.git` file points there.
    public var hostMounts: [String] {
        switch target.kind {
        case .mainCheckout: return [target.path]
        case .worktree: return [target.path, target.gitDirectoryPath]
        }
    }

    public var runArguments: [String] {
        var args = ["run", "--detach", "--name", containerName,
                    "--cpus", String(settings.cpus), "--memory", "\(settings.memoryGB)G",
                    "--publish", "127.0.0.1:\(hostPort):\(Self.editorPort)",
                    "--label", "code-grail.path=\(target.path)"]

        // Only what the entrypoint needs: folder owners, firewall and the switch to the dev user.
        args += ["--cap-drop", "ALL"]
        for capability in ["CHOWN", "SETUID", "SETGID"] {
            args += ["--cap-add", capability]
        }
        if settings.firewallEnabled {
            args += ["--cap-add", "NET_ADMIN", "--cap-add", "NET_RAW"]
        }
        if settings.readOnlyRoot {
            args += ["--read-only", "--tmpfs", "/tmp", "--tmpfs", "/run", "--tmpfs", "/home/dev"]
        }

        for path in hostMounts {
            args += ["--volume", "\(path):\(path)"]
        }
        args += ["--volume", "\(Self.dataVolumeName(for: target)):/data/server"]
        args += sharedFolders.runArguments
        args += hostClaude?.runArguments ?? []

        args += ["--env", "WW_TOKEN=\(token)",
                 "--env", "WW_BASE_PATH=\(basePath)",
                 "--env", "WW_FIREWALL=\(settings.firewallEnabled ? "on" : "off")",
                 "--env", "WW_AI_FEATURES=\(settings.editorAssistant == .copilot ? "on" : "off")",
                 // The firewall of the container finds the addresses of exact host names only: it skips `*.example.com`.
                 "--env", "WW_EXTRA_HOSTS=\(extraAllowedHosts.filter { !$0.hasPrefix("*.") }.joined(separator: ","))",
                 "--env", "WW_PORTS=" + ports.map { "\($0.relayPort):\($0.containerPort)" }.joined(separator: ",")]
        for port in ports {
            args += ["--publish", "127.0.0.1:\(port.hostPort):\(port.relayPort)"]
        }
        if let gitIdentity {
            for key in ["GIT_AUTHOR_NAME", "GIT_COMMITTER_NAME"] {
                args += ["--env", "\(key)=\(gitIdentity.name)"]
            }
            for key in ["GIT_AUTHOR_EMAIL", "GIT_COMMITTER_EMAIL"] {
                args += ["--env", "\(key)=\(gitIdentity.email)"]
            }
        }
        for variable in pushEnvironment {
            args += ["--env", variable]
        }

        args += ["--workdir", target.path, ImageFiles.imageTag]
        return args
    }

    /// The run arguments without the values of the tokens, for the log that the app shows.
    public var loggedRunArguments: [String] {
        runArguments.map { argument in
            for key in ["WW_TOKEN=", "WW_GIT_TOKEN="] where argument.hasPrefix(key) {
                return key + "***"
            }
            return argument
        }
    }

    /// The git host for pushes, or `nil` when there is no token or no host.
    public var pushHost: String? {
        let host = settings.gitHost.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let gitToken, !gitToken.isEmpty, !host.isEmpty else { return nil }
        return host
    }

    /// The hosts from the settings, and the push host, which the firewall must allow.
    public var extraAllowedHosts: [String] {
        guard let pushHost, !settings.extraAllowedHosts.contains(pushHost) else { return settings.extraAllowedHosts }
        return settings.extraAllowedHosts + [pushHost]
    }

    /// Variables for pushes: the token for the credential helper of the image, and a rewrite of
    /// SSH addresses to HTTPS, because the container has no SSH keys.
    var pushEnvironment: [String] {
        guard let pushHost, let gitToken else { return [] }
        let rewrite = "url.https://\(pushHost)/.insteadOf"
        return ["WW_GIT_HOST=\(pushHost)", "WW_GIT_TOKEN=\(gitToken)", "GIT_CONFIG_COUNT=2",
                "GIT_CONFIG_KEY_0=\(rewrite)", "GIT_CONFIG_VALUE_0=git@\(pushHost):",
                "GIT_CONFIG_KEY_1=\(rewrite)", "GIT_CONFIG_VALUE_1=ssh://git@\(pushHost)/"]
    }

    /// The address that the web view opens.
    public var editorURL: URL {
        Self.editorURL(port: proxyPort ?? hostPort, basePath: basePath, token: token, folder: target.path)
    }

    /// The address of the VS Code page of `folder`, on 127.0.0.1.
    public static func editorURL(port: Int, basePath: String, token: String, folder: String) -> URL {
        var components = URLComponents()
        components.scheme = "http"
        components.host = "127.0.0.1"
        components.port = port
        components.path = basePath + "/"
        components.queryItems = [URLQueryItem(name: "tkn", value: token),
                                 URLQueryItem(name: "folder", value: folder)]
        return components.url!
    }

    /// FNV-1a hash, so that the same path always gives the same name.
    static func shortHash(_ text: String) -> String {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in text.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x0000_0100_0000_01b3
        }
        return String(String(hash, radix: 16).suffix(6))
    }
}
