import Foundation

/// Reads the names of the targets in a makefile, without running `make`: a makefile can run commands when `make` reads it.
enum MakeTargets {
    private static let characters = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789._/-")

    /// The targets in the order of the file. A name with a point or a slash is most likely a file that the makefile
    /// builds, so it counts only when `.PHONY` has it. Names from variables and patterns are left out.
    static func names(in text: String) -> [String] {
        var phony: Set<String> = []
        var targets: [String] = []
        let lines = text.replacing("\\\r\n", with: " ").replacing("\\\n", with: " ").split(whereSeparator: \.isNewline)
        for line in lines {
            guard let colon = line.firstIndex(of: ":") else { continue }
            let rest = line[line.index(after: colon)...]
            // `NAME := value` and `NAME ::= value` set a variable.
            guard rest.firstMatch(of: #/^:{0,2}=/#) == nil else { continue }
            let names = line[..<colon].split(separator: " ").map(String.init)
            if names == [".PHONY"] {
                phony.formUnion(rest.split(whereSeparator: \.isWhitespace).map(String.init))
            } else if line.first?.isWhitespace == false, names.allSatisfy(isName) {
                targets += names.filter { !targets.contains($0) }
            }
        }
        return targets.filter { phony.contains($0) || !$0.contains(where: { "./".contains($0) }) }
    }

    /// `_name` and `.NAME` are internal targets. `-name` would be an option.
    private static func isName(_ name: String) -> Bool {
        guard let first = name.first, first.isLetter || first.isNumber else { return false }
        return name.unicodeScalars.allSatisfy(characters.contains)
    }
}
