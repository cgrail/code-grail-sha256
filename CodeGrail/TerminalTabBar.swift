import SwiftUI
import WorkspaceCore

/// The tabs of the terminal view, **Split** and **+**. The menu of **+** opens a shell in the container
/// or on the Mac, and selects the default terminal.
struct TerminalTabBar: View {
    @Environment(AppModel.self) private var model
    let target: EditorTarget
    let tabs: TerminalTabs<TerminalPane>

    var body: some View {
        let terminals = model.terminals
        let profiles = TerminalProfile.all(macShells: terminals.macShells)
        HStack(spacing: 2) {
            ForEach(tabs.tabs) { tab in
                tabLabel(tab, isSelected: tab.id == tabs.selectedID)
            }
            Spacer()
            Button { terminals.split(splitProfile, for: target) } label: {
                Image(systemName: "square.split.2x1")
            }
            .buttonStyle(.borderless)
            .help("Split the terminal: open one more shell of the same kind next to it.")
            Menu {
                ForEach(profiles, id: \.self) { profile in
                    Button(profile.title) { terminals.open(profile, for: target) }
                }
                Divider()
                Menu("Split Terminal") {
                    ForEach(profiles, id: \.self) { profile in
                        Button(profile.title) { terminals.split(profile, for: target) }
                    }
                }
                Picker("Default Terminal", selection: Binding(
                    get: { model.defaultTerminal },
                    set: { model.settings.defaultTerminal = $0.id })) {
                    ForEach(profiles, id: \.self) { Text($0.title).tag($0) }
                }
            } label: {
                Image(systemName: "plus")
            } primaryAction: {
                terminals.open(model.defaultTerminal, for: target)
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .help("Open a new terminal with the default terminal. Open the menu for other shells and the default terminal.")
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
    }

    /// The shell of the last pane of the selected tab, else the default terminal.
    private var splitProfile: TerminalProfile {
        tabs.tabs.first { $0.id == tabs.selectedID }?.panes.last?.profile ?? model.defaultTerminal
    }

    private func tabLabel(_ tab: TerminalTabs<TerminalPane>.Tab, isSelected: Bool) -> some View {
        let profile = tab.panes.first?.profile ?? .container
        return HStack(spacing: 6) {
            Label(profile.title, systemImage: profile.isContainer ? "shippingbox" : "laptopcomputer")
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
