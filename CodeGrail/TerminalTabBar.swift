import SwiftUI
import WorkspaceCore

/// The tabs of the terminal view, and buttons for a new shell in the container, a new shell on the Mac and **Split**.
/// The `…` menu opens other shells and selects the default terminal.
struct TerminalTabBar: View {
    @Environment(AppModel.self) private var model
    let target: EditorTarget
    let tabs: TerminalTabs<TerminalPane>

    var body: some View {
        let terminals = model.terminals
        let profiles = TerminalProfile.all(macShells: terminals.macShells)
        let mac = TerminalProfile.mac(default: model.settings.defaultTerminal, macShells: terminals.macShells)
        HStack(spacing: 2) {
            ForEach(tabs.tabs) { tab in
                tabLabel(tab, isSelected: tab.id == tabs.selectedID)
            }
            Spacer()
            Button { terminals.open(.container, for: target) } label: {
                NewTerminalIcon(profile: .container)
            }
            .help("Open a new terminal in the container.")
            if let mac {
                Button { terminals.open(mac, for: target) } label: {
                    NewTerminalIcon(profile: mac)
                }
                .help("Open a new terminal on the Mac: \(mac.title).")
            }
            Button { terminals.split(for: target, default: model.defaultTerminal) } label: {
                Image(systemName: "square.split.2x1")
            }
            .help("Split the terminal: open one more shell of the same kind next to it (⌘D).")
            Menu {
                ForEach(profiles, id: \.self) { profile in
                    Button("New \(profile.title)") { terminals.open(profile, for: target) }
                }
                Divider()
                Menu("Split Terminal") {
                    ForEach(profiles, id: \.self) { profile in
                        Button(profile.title) { terminals.split(profile, for: target) }
                    }
                }
                Picker("Default Terminal (⌘T)", selection: Binding(
                    get: { model.defaultTerminal },
                    set: { model.settings.defaultTerminal = $0.id })) {
                    ForEach(profiles, id: \.self) { Text($0.title).tag($0) }
                }
            } label: {
                Image(systemName: "ellipsis")
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .help("Open other shells and select the default terminal.")
        }
        .buttonStyle(.borderless)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
    }

    private func tabLabel(_ tab: TerminalTabs<TerminalPane>.Tab, isSelected: Bool) -> some View {
        let profile = tab.panes.first?.profile ?? .container
        return HStack(spacing: 6) {
            Label(profile.title, systemImage: profile.symbol)
            if tab.panes.count > 1 {
                Text("+\(tab.panes.count - 1)").foregroundStyle(.secondary)
            }
            Button { model.terminals.close(tabID: tab.id, path: target.path) } label: {
                Image(systemName: "xmark").font(.caption2)
            }
            .buttonStyle(.plain)
            .help("End the shells of this tab and close it.")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(isSelected ? AnyShapeStyle(.quaternary) : AnyShapeStyle(.clear), in: RoundedRectangle(cornerRadius: 6))
        .contentShape(Rectangle())
        .onTapGesture { model.terminals.tabs[target.path]?.selectedID = tab.id }
    }
}

/// The symbol of a profile with a small plus at the bottom right, for the buttons that open a new terminal.
struct NewTerminalIcon: View {
    let profile: TerminalProfile

    var body: some View {
        Image(systemName: profile.symbol)
            .font(.system(size: 15))
            .overlay(alignment: .bottomTrailing) {
                Image(systemName: "plus.circle.fill")
                    .font(.system(size: 9, weight: .bold))
                    .background(Circle().fill(.background))
                    .offset(x: 4, y: 3)
            }
            .padding(.trailing, 4)
            .frame(width: 26, height: 22)
            .contentShape(Rectangle())
    }
}

extension TerminalProfile {
    var symbol: String { isContainer ? "shippingbox" : "laptopcomputer" }
}
