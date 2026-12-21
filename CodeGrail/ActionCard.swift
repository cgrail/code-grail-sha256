import SwiftUI

/// The label of an action in the look of the buttons of GitHub Desktop:
/// an icon, a title with a line under it, and an optional badge at the right.
struct ActionCardLabel: View {
    let systemImage: String
    let title: String
    let detail: String
    var badge: String?
    var isBusy = false

    var body: some View {
        HStack(spacing: 12) {
            if isBusy {
                ProgressView().controlSize(.small).frame(width: 20)
            } else {
                Image(systemName: systemImage).font(.title3.weight(.semibold)).frame(width: 20)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.headline).lineLimit(1)
                Text(detail).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 0)
            if let badge {
                Text(badge)
                    .font(.caption.weight(.semibold).monospacedDigit())
                    .padding(.horizontal, 8).padding(.vertical, 2)
                    .background(.tint.opacity(0.18), in: Capsule())
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }
}

/// A button of the header of a page. All pages show their actions as a row of these, under the name.
struct ActionCardButton: View {
    let systemImage: String
    let title: String
    let detail: String
    var badge: String?
    var isBusy = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ActionCardLabel(systemImage: systemImage, title: title, detail: detail, badge: badge, isBusy: isBusy)
        }
        .buttonStyle(.plain)
        .actionCard()
        .disabled(isBusy)
    }
}

extension View {
    /// The tinted box around an action card, which fills the width of its column.
    func actionCard() -> some View {
        background(.tint.opacity(0.1), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(.tint.opacity(0.35)))
    }
}
