import SwiftUI
import WorkspaceCore

/// The folder whose editor got ready while the user looked at another view of it.
struct ReadyNotice: Equatable {
    let id = UUID()
    let path: String
    let text: String
}

extension AppModel {
    /// The editor of `target` is ready. The view that the user looks at stays, and a toast offers the default view.
    func noteReady(_ target: EditorTarget) {
        guard selectedPath == target.path, let shownView, shownView != openedView else { return }
        // Until now, the folder showed Overview because it did not run. Keep it until the user goes to another folder.
        if shownView == .overview { heldOverviewPath = target.path }
        let name = switch settings.runtime(target) {
        case .mac: "VS Code"
        case .container: "The container"
        case .vm: "The VM"
        }
        readyNotice = ReadyNotice(path: target.path, text: "\(name) is ready.")
    }

    /// The view that a running folder opens in: the setting **Open projects in**.
    var openedView: WorkView {
        WorkView.shown(picked: nil, default: settings.defaultView, isProject: false, hidden: settings.hiddenViews)
    }

    func openReadyView(_ notice: ReadyNotice) {
        heldOverviewPath = nil
        terminals.pickedViews[notice.path] = nil
        readyNotice = nil
    }
}

/// Says at the bottom of the window that the container is ready. It goes away by itself and never changes the view.
struct ReadyToast: View {
    @Environment(\.theme) private var theme
    @Environment(AppModel.self) private var model

    var body: some View {
        ZStack {
            if let notice = model.readyNotice, isCurrent(notice) {
                toast(notice).transition(.opacity)
            }
        }
        .animation(.default, value: model.readyNotice)
    }

    /// `false` when the user went to another folder or opened the view, or when the container stopped.
    private func isCurrent(_ notice: ReadyNotice) -> Bool {
        guard case .running = model.sessions[notice.path]?.state else { return false }
        return model.selectedPath == notice.path && model.shownView != model.openedView
    }

    private func toast(_ notice: ReadyNotice) -> some View {
        HStack(spacing: 12) {
            Label(notice.text, systemImage: "checkmark.circle.fill").foregroundStyle(theme.success)
            if model.openedView != .overview {
                Button("Open \(model.openedView.title)") { model.openReadyView(notice) }
            }
            Button { model.readyNotice = nil } label: { Image(systemName: "xmark") }
                .buttonStyle(.borderless)
                .help("Close")
                .accessibilityLabel("Close")
        }
        .padding(.horizontal, 16).padding(.vertical, 10)
        .background(.regularMaterial, in: Capsule())
        .overlay { Capsule().strokeBorder(.separator) }
        .shadow(color: .black.opacity(0.15), radius: 8, y: 2)
        .padding(.bottom, 20)
        .task(id: notice.id) {
            AccessibilityNotification.Announcement(notice.text).post()
            try? await Task.sleep(for: .seconds(8))
            if !Task.isCancelled { model.readyNotice = nil }
        }
    }
}
