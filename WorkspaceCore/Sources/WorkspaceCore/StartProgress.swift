import Foundation

/// The steps of an editor start, in order.
public enum StartStep: Int, CaseIterable, Sendable {
    case services = 1
    case image
    case container
    case editor

    /// The title of the step. `vm` gives the steps of a start in a VM of Tart.
    public func title(vm: Bool = false) -> String {
        switch self {
        case .services: return vm ? "Checking the VMs of Tart" : "Starting the container services"
        case .image: return vm ? "Downloading the VM image" : "Building the container image"
        case .container: return vm ? "Starting the VM" : "Starting the container"
        case .editor: return "Waiting for the editor"
        }
    }

    /// What can take long in this step. Empty when nothing takes long. `image` is the image of the VM.
    public func detail(vm: Bool = false, image: VMImage = .standard) -> String {
        switch self {
        case .services: return vm ? "" : "The first start installs the Linux kernel of the container tool."
        case .image: return vm ? "The first download of \(image.title) is \(image.downloadGB) GB." : "The first build takes some minutes."
        case .container: return vm ? "macOS starts in the VM." : ""
        case .editor: return vm ? "The first start downloads VS Code into the VM." : "The first start downloads the VS Code server."
        }
    }

    /// For example `Step 2 of 4: Building the container image`.
    public func label(vm: Bool = false) -> String {
        "Step \(rawValue) of \(Self.allCases.count): \(title(vm: vm))"
    }
}

/// What an editor start tells the app while it runs.
public enum StartEvent: Equatable, Sendable {
    case step(StartStep)
    /// Output of a command on the Mac, also in parts of lines.
    case output(String)
    /// The last lines of the container output. Each event replaces the one before.
    case containerOutput(String)
}

public typealias StartReport = @Sendable (StartEvent) -> Void

/// The output of an editor start, shown in the app as a log.
public struct StartLog: Equatable, Sendable {
    /// Only the last lines stay, so that a long build does not fill the memory.
    public static let maxLines = 500

    public private(set) var lines: [String] = []
    public private(set) var containerOutput = ""
    private var partialLine = ""

    public init() {}

    /// Adds command output. A carriage return starts its line again, as in a terminal.
    public mutating func append(_ text: String) {
        // Swift reads "\r\n" as one character, so it would not split there.
        let normalized = (partialLine + text).replacingOccurrences(of: "\r\n", with: "\n")
        var parts = normalized.components(separatedBy: "\n")
        partialLine = parts.removeLast()
        lines += parts.map(Self.visiblePart)
        if lines.count > Self.maxLines {
            lines.removeFirst(lines.count - Self.maxLines)
        }
    }

    /// Sets the last lines of the container output. Returns the text to add to a log file that only grows:
    /// a heading the first time, then only the lines that are new since the last call.
    @discardableResult
    public mutating func setContainerOutput(_ text: String) -> String {
        let old = containerOutput.isEmpty ? [] : containerOutput.components(separatedBy: "\n")
        let new = text.isEmpty ? [] : text.components(separatedBy: "\n")
        containerOutput = text
        let added = Array(new.dropFirst(Self.overlap(old, new)))
        guard !added.isEmpty else { return "" }
        return (old.isEmpty ? "\nContainer output:\n" : "") + added.joined(separator: "\n") + "\n"
    }

    /// The most lines at the end of `old` that are also at the start of `new`.
    static func overlap(_ old: [String], _ new: [String]) -> Int {
        for count in stride(from: min(old.count, new.count), to: 0, by: -1)
        where old.suffix(count).elementsEqual(new.prefix(count)) {
            return count
        }
        return 0
    }

    /// All lines, then the container output under its own heading.
    public var text: String {
        var all = lines
        if !partialLine.isEmpty { all.append(Self.visiblePart(partialLine)) }
        if !containerOutput.isEmpty {
            if !all.isEmpty { all.append("") }
            all += ["Container output:", containerOutput]
        }
        return all.joined(separator: "\n")
    }

    /// The line that a terminal shows last, for example the progress of a download.
    /// The container output comes after the commands, so its last line is the newest.
    public var lastLine: String {
        if let line = containerOutput.split(separator: "\n").last(where: { !$0.trimmingCharacters(in: .whitespaces).isEmpty }) {
            return String(line)
        }
        return partialLine.isEmpty ? (lines.last ?? "") : Self.visiblePart(partialLine)
    }

    /// The time since the start, for example `2:05`.
    public static func elapsedText(seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds))
        return String(format: "%d:%02d", total / 60, total % 60)
    }

    /// The text after the last carriage return: what a terminal shows of the line.
    static func visiblePart(_ line: String) -> String {
        let trimmed = line.hasSuffix("\r") ? String(line.dropLast()) : line
        return trimmed.components(separatedBy: "\r").last ?? trimmed
    }
}
