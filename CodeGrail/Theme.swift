import SwiftUI
import WorkspaceCore

/// The colors of the app. Views read them with `@Environment(\.theme)`, so the theme in the settings changes the whole app.
/// Use these names, not fixed colors like `.green`, so that a new theme needs only a new `Theme` value.
struct Theme {
    /// Buttons, links, chips and the dot of the selected item.
    var accent: Color
    /// The color next to the accent, for example for the memory graph.
    var second: Color
    /// The fill of the selected item in the lists of **Git**. It is dark, so the text on it is white.
    var selection: Color
    var onSelection = Color.white
    /// The fill of a selected item in a list without the keyboard focus, like in the Finder. The text on it stays dark.
    var inactiveSelection = Color(nsColor: .unemphasizedSelectedContentBackgroundColor)
    /// Added lines and new files.
    var added = Color.green
    /// Removed lines and deleted files.
    var removed = Color.red
    var modified = Color.orange
    var renamed = Color.blue
    /// A running editor, a met requirement and an allowed connection.
    var success = Color.green
    var warning = Color.orange
    /// Errors, a failed editor and a blocked connection.
    var danger = Color.red
    /// The largest items of **Folder Sizes**, in the order of their size. The items after them are gray.
    var map: [Color] = [.blue, .orange, .green, .purple, .pink, .teal]
    /// The background of a page with cards or a form, like **Overview** and **Settings**.
    var page = Color(nsColor: .underPageBackgroundColor)

    func mapColor(_ index: Int) -> Color { index < map.count ? map[index] : .gray }

    /// **Retro** replaces the accent color: light blue on blue.
    static let retro = Theme(accent: Color(hex: Retro.text), second: Color(hex: Retro.lightBlue),
                             selection: Color(hex: Retro.lightBlue), page: Color(hex: Retro.blue))
}

extension AppTheme {
    var colors: Theme {
        switch self {
        case .ocean:
            Theme(accent: .blue, second: .purple, selection: Color(red: 0.04, green: 0.38, blue: 0.80))
        case .grape:
            Theme(accent: .purple, second: .pink, selection: Color(red: 0.42, green: 0.22, blue: 0.70))
        case .forest:
            Theme(accent: Color(red: 0.13, green: 0.58, blue: 0.36), second: .teal,
                  selection: Color(red: 0.06, green: 0.42, blue: 0.26))
        case .graphite:
            Theme(accent: Color(red: 0.38, green: 0.41, blue: 0.46), second: .blue,
                  selection: Color(red: 0.27, green: 0.29, blue: 0.33))
        }
    }
}

extension EnvironmentValues {
    @Entry var theme = AppTheme.ocean.colors
}

extension View {
    /// Gives the views below the colors of `theme`, or of **Retro**. The tint also colors buttons, links and pickers.
    /// Gives macOS the appearance, so the web views of VS Code follow it, and the terminal its colors.
    func theme(_ theme: AppTheme, appearance: AppAppearance, terminalMatchesApp: Bool) -> some View {
        let colors = appearance == .retro ? Theme.retro : theme.colors
        return environment(\.theme, colors).tint(colors.accent)
            .fontDesign(appearance == .retro ? .monospaced : nil)
            .modifier(AppearanceSync(appearance: appearance, terminalMatchesApp: terminalMatchesApp))
    }

    /// The look of the selected item in the lists of **Git**: white text on the selection color in the list with the
    /// keyboard focus (`active`), and a gray fill in the other lists.
    func gitSelected(_ selected: Bool, active: Bool = true, inset: CGFloat = 0) -> some View {
        modifier(GitSelected(selected: selected, active: active, inset: inset))
    }
}

private struct GitSelected: ViewModifier {
    @Environment(\.theme) private var theme
    let selected: Bool
    let active: Bool
    let inset: CGFloat

    func body(content: Content) -> some View {
        let emphasized = selected && active
        content
            .foregroundStyle(emphasized ? theme.onSelection : Color.primary)
            // A row with the selection color tells its status icons to turn white.
            .environment(\.backgroundProminence, emphasized ? .increased : .standard)
            .background {
                if selected {
                    RoundedRectangle(cornerRadius: 8).fill(active ? theme.selection : theme.inactiveSelection).padding(inset)
                }
            }
    }
}

private struct AppearanceSync: ViewModifier {
    /// The appearance of the window: it follows macOS when the setting is **System**.
    @Environment(\.colorScheme) private var colorScheme
    let appearance: AppAppearance
    let terminalMatchesApp: Bool

    func body(content: Content) -> some View {
        content
            .onChange(of: appearance, initial: true) {
                NSApp.appearance = switch appearance {
                case .system: nil
                case .light: NSAppearance(named: .aqua)
                case .dark, .retro: NSAppearance(named: .darkAqua)
                }
            }
            .onChange(of: appearance.terminalColors(matchesApp: terminalMatchesApp, systemDark: colorScheme == .dark),
                      initial: true) { _, colors in
                GhosttyRuntime.shared.apply(colors: colors)
            }
    }
}

extension Color {
    /// A color from hex like `352879`, without `#`.
    init(hex: String) {
        let value = Int(hex, radix: 16) ?? 0
        self.init(red: Double(value >> 16 & 0xff) / 255, green: Double(value >> 8 & 0xff) / 255, blue: Double(value & 0xff) / 255)
    }
}
