/// The color set of the app. The app maps each theme to its colors.
public enum AppTheme: String, Codable, CaseIterable, Sendable {
    case ocean
    case grape
    case forest
    case graphite

    public var title: String {
        switch self {
        case .ocean: return "Ocean"
        case .grape: return "Grape"
        case .forest: return "Forest"
        case .graphite: return "Graphite"
        }
    }
}
