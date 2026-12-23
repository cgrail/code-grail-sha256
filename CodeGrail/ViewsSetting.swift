import SwiftUI
import WorkspaceCore

/// **Views** in **Settings**: turns the views at the top of the window on and off. A drag of a row changes their order.
/// One row of the form holds all of them, because a form does not move its own rows.
struct ViewsSetting: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let views = model.settings.orderedViews
        VStack(spacing: 0) {
            ForEach(views, id: \.self) { view in
                row(view, isFirst: view == views.first, isLast: view == views.last)
            }
            .reorderable()
        }
        .reorderContainer(for: WorkView.self, itemID: \.self) { difference in
            guard let view = difference.sources.first else { return }
            switch difference.destination.position {
            case .before(let next): move(view, before: next)
            case .end: move(view, before: nil)
            }
        }
    }

    private func row(_ view: WorkView, isFirst: Bool, isLast: Bool) -> some View {
        let views = model.settings.orderedViews
        let index = views.firstIndex(of: view) ?? 0
        let up = { move(view, before: views[index - 1]) }
        let down = { move(view, before: index + 2 < views.count ? views[index + 2] : nil) }
        return HStack(spacing: 10) {
            Image(systemName: "line.3.horizontal").foregroundStyle(.tertiary).accessibilityHidden(true)
            Text(view.title)
            Spacer()
            Toggle(view.title, isOn: isShown(view)).labelsHidden().toggleStyle(.switch)
        }
        .padding(.vertical, 8)
        .contentShape(Rectangle())
        .overlay(alignment: .bottom) { if !isLast { Divider() } }
        .help("Drag to change the order")
        .contextMenu {
            Button("Move Up", action: up).disabled(isFirst)
            Button("Move Down", action: down).disabled(isLast)
        }
        .accessibilityActions {
            if !isFirst { Button("Move Up", action: up) }
            if !isLast { Button("Move Down", action: down) }
        }
    }

    private func move(_ view: WorkView, before next: WorkView?) {
        withAnimation { model.settings.moveView(view, before: next) }
    }

    private func isShown(_ view: WorkView) -> Binding<Bool> {
        Binding(
            get: { !model.settings.hiddenViews.contains(view) },
            set: { shown in
                model.settings.hiddenViews.removeAll { $0 == view }
                guard !shown else { return }
                model.settings.hiddenViews.append(view)
                // The folders that show the view go back to their default view.
                model.terminals.pickedViews = model.terminals.pickedViews.filter { $0.value != view }
            })
    }
}
