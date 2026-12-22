import Foundation

/// Reads the files that describe a project, like `package.json`, on the Mac.
public enum ProjectFile {
    static let maxBytes = 1_000_000

    /// The text of the file, or `nil` when it is not a normal file of at most 1 MB. A program in the container can write
    /// the folder: a link could point to another file of the Mac, and a read of a pipe would not end.
    public static func read(_ path: String) -> String? {
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: path),
              attributes[.type] as? FileAttributeType == .typeRegular,
              let size = attributes[.size] as? Int, size <= maxBytes else { return nil }
        return try? String(contentsOfFile: path, encoding: .utf8)
    }

    /// The JSON object in the text, or `nil`.
    static func object(_ text: String?) -> [String: Any]? {
        text.flatMap { try? JSONSerialization.jsonObject(with: Data($0.utf8)) as? [String: Any] }
    }

    /// The first group of the first match of `pattern` in `text`.
    static func match(_ pattern: String, in text: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let range = Range(match.range(at: 1), in: text) else { return nil }
        return String(text[range])
    }
}
