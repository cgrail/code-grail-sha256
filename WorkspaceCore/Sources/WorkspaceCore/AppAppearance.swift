import Foundation

/// Light or dark, for the app, VS Code and the terminal. `AppTheme` stays the accent color.
public enum AppAppearance: String, Codable, CaseIterable, Sendable {
    /// Follows macOS.
    case system
    case light
    case dark
    /// Blue and light blue, like the start screen of an 8-bit home computer. Dark for macOS.
    case retro

    public var title: String {
        switch self {
        case .system: return "System"
        case .light: return "Light"
        case .dark: return "Dark"
        case .retro: return "Retro"
        }
    }

    /// The colors of the terminal, as lines of a Ghostty config that come after the Ghostty files of the user.
    /// `nil` keeps the colors of the user, dark by default. `matchesApp` false keeps them also in light mode.
    /// - Parameter systemDark: `true` when macOS is in dark mode. Only `system` reads it.
    public func terminalColors(matchesApp: Bool, systemDark: Bool) -> String? {
        guard matchesApp else { return nil }
        switch self {
        case .system: return systemDark ? nil : Self.lightTerminal
        case .light: return Self.lightTerminal
        case .dark: return nil
        case .retro: return Self.retroTerminal
        }
    }

    static let lightTerminal = config(background: "ffffff", foreground: "1d1d1f", selection: "b4d7ff", palette: [
        "000000", "c23621", "1f8a1f", "8a7a00", "2c4fd6", "b02fb0", "1a8a96", "8e8e93",
        "5e5e63", "e0402b", "2aa52a", "a08f00", "4a6cf0", "c94ac9", "2aa3b0", "1d1d1f",
    ])

    static let retroTerminal = config(background: Retro.blue, foreground: Retro.text, selection: Retro.lightBlue, palette: [
        "000000", "9a6759", "9ad284", "b8c76f", Retro.lightBlue, "a57bc4", "70a4b2", "959595",
        "6c6c6c", "c38a7c", "b9f0a4", "e0ec9c", Retro.text, "c69be0", "9ed5e1", "ffffff",
    ])

    private static func config(background: String, foreground: String, selection: String, palette: [String]) -> String {
        (["background = #\(background)", "foreground = #\(foreground)", "cursor-color = #\(foreground)",
          "selection-background = #\(selection)", "selection-foreground = #\(foreground)"]
            + palette.enumerated().map { "palette = \($0.offset)=#\($0.element)" })
            .joined(separator: "\n") + "\n"
    }
}

/// The colors of **Retro**, in hex without `#`.
public enum Retro {
    public static let blue = "352879"
    /// The border of the screen.
    public static let lightBlue = "6c5eb5"
    /// Lighter than the border, so that text is easy to read on `blue`.
    public static let text = "b5adff"
    /// The side bars, darker than `blue`.
    public static let deepBlue = "2a1f66"
}
