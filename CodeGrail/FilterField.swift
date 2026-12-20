import SwiftUI

/// A small text field that filters a list while the user types. Escape or the clear button empties it.
struct FilterField: View {
    @Binding var text: String
    var prompt = "Filter"
    /// The field takes the keyboard focus each time this count changes.
    var focusRequests = 0
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary).accessibilityHidden(true)
            TextField(prompt, text: $text)
                .textFieldStyle(.plain)
                .focused($focused)
                .onChange(of: focusRequests) { focused = true }
                .onExitCommand { text = "" }
            if !text.isEmpty {
                Button { text = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear Filter")
            }
        }
        .font(.body.weight(.regular))
        .padding(.horizontal, 7)
        .frame(height: 26)
        .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 7))
        .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(Color(nsColor: .separatorColor)))
    }
}
