import SwiftUI

/// A row of settings in a card: the label at the left, and the value in one column with the values of the other rows.
struct SettingRow<Content: View>: View {
    let title: String
    /// Without an icon, its place stays empty, so the labels align.
    var systemImage: String?
    /// `.top` for a value with more lines, so the label stays at its first line.
    var alignment = VerticalAlignment.center
    @ViewBuilder let content: Content

    init(_ title: String, systemImage: String? = nil, alignment: VerticalAlignment = .center, @ViewBuilder content: () -> Content) {
        self.title = title
        self.systemImage = systemImage
        self.alignment = alignment
        self.content = content()
    }

    var body: some View {
        HStack(alignment: alignment, spacing: 8) {
            HStack(spacing: 8) {
                Group {
                    if let systemImage { Image(systemName: systemImage) } else { Color.clear.frame(height: 1) }
                }
                .frame(width: 20)
                Text(title).lineLimit(1)
            }
            .foregroundStyle(.secondary)
            .frame(width: 150, alignment: .leading)
            content
            Spacer(minLength: 0)
        }
    }
}
