import SwiftUI
import WorkspaceCore

/// The tabs of the terminal view with a **+** after the last tab, like in a browser,
/// and buttons for a new shell in the container, a new shell on the Mac and **Split**.
/// The `…` menu opens other shells and selects the default terminal.
/// With `vertical`, the tabs are a column for the left side, with the buttons at its bottom.
struct TerminalTabBar: View {
    @Environment(\.theme) private var theme
    @Environment(AppModel.self) private var model
    let target: EditorTarget
    let tabs: TerminalTabs<TerminalPane>
    var vertical = false

    var body: some View {
        Group {
            if vertical {
                VStack(alignment: .leading, spacing: 8) {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 2) {
                            ForEach(tabs.tabs) { tabLabel($0, isSelected: $0.id == tabs.selectedID) }
                            newTabButton.padding(.horizontal, 6)
                        }
                    }
                    HStack(spacing: 2) { buttons }
                }
                .padding(.vertical, 4)
                .frame(width: 180)
            } else {
                HStack(spacing: 2) {
                    ForEach(tabs.tabs) { tabLabel($0, isSelected: $0.id == tabs.selectedID) }
                    newTabButton
                    Spacer()
                    buttons
                }
                .padding(.vertical, 4)
            }
        }
        .buttonStyle(.borderless)
        .padding(.horizontal, 8)
    }

    /// Opens a tab with the default terminal. In a VM or on the Mac, a container shell opens there.
    private var newTabButton: some View {
        Button { model.terminals.open(model.defaultTerminal, for: target) } label: {
            Image(systemName: "plus").frame(width: 24, height: 22).contentShape(Rectangle())
        }
        .help("Open a new tab with the default terminal")
        .accessibilityLabel("New Tab")
    }

    @ViewBuilder private var buttons: some View {
        let terminals = model.terminals
        let profiles = TerminalProfile.all(macShells: terminals.macShells)
        let runtime = model.runtime(target)
        // A folder on the Mac opens only shells on the Mac.
        let shells = TerminalProfile.all(macShells: terminals.macShells, runtime: runtime)
        let mac = model.macTerminal
        if runtime != .mac {
            let sandbox = TerminalProfile.sandbox(runtime, macShells: terminals.macShells)
            Button { terminals.open(sandbox, for: target) } label: {
                NewTerminalIcon(profile: sandbox)
            }
            .help("Open a new terminal in the \(runtime == .vm ? "VM" : "container") (⌘T).")
        }
        if let mac {
            Button { terminals.open(mac, for: target) } label: {
                NewTerminalIcon(profile: mac)
            }
            .help("Open a new terminal on the Mac: \(mac.title) (⇧⌘T).")
        }
        SplitButton(target: target)
        Menu {
            ForEach(shells, id: \.self) { profile in
                Button("New \(profile.title)") { terminals.open(profile, for: target) }
            }
            Divider()
            Menu("Split Right") {
                ForEach(shells, id: \.self) { profile in
                    Button(profile.title) { terminals.split(profile, down: false, for: target, default: profile) }
                }
            }
            Menu("Split Down") {
                ForEach(shells, id: \.self) { profile in
                    Button(profile.title) { terminals.split(profile, down: true, for: target, default: profile) }
                }
            }
            Picker("Default Terminal", selection: Binding(
                get: { model.defaultTerminal },
                set: { model.settings.defaultTerminal = $0.id })) {
                ForEach(profiles, id: \.self) { Text($0.title).tag($0) }
            }
            Toggle("Tabs on the Left", isOn: Binding(get: { model.settings.terminalTabsOnLeft },
                                                     set: { model.settings.terminalTabsOnLeft = $0 }))
        } label: {
            Image(systemName: "ellipsis")
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("Open other shells, select the default terminal and the place of the tabs.")
    }

    private func tabLabel(_ tab: TerminalTabs<TerminalPane>.Tab, isSelected: Bool) -> some View {
        let profile = tab.panes.first?.profile ?? .container
        return HStack(spacing: 6) {
            Label(profile.title, systemImage: profile.symbol).lineLimit(1)
            if model.terminals.asksForAttention(tab) {
                Image(systemName: "bell.badge.fill").foregroundStyle(theme.warning)
                    .help("A program in this tab waits for you, for example a question of Claude Code")
            }
            if tab.panes.count > 1 {
                Text("+\(tab.panes.count - 1)").foregroundStyle(.secondary)
            }
            if vertical { Spacer(minLength: 0) }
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

/// Splits the terminal to the right. With Shift held down, it splits down and shows the symbol of that split.
struct SplitButton: View {
    @Environment(AppModel.self) private var model
    let target: EditorTarget
    @State private var isShiftDown = false
    @State private var monitor: Any?

    var body: some View {
        Button {
            model.terminals.split(down: isShiftDown, for: target, default: model.defaultTerminal)
        } label: {
            Image(systemName: isShiftDown ? "square.split.1x2" : "square.split.2x1")
        }
        .help("Split the terminal to the right (⌘D). Hold Shift to split down (⇧⌘D).")
        // SwiftUI on macOS 14 cannot see Shift, so the button watches the key while the pointer is on it.
        .onHover { isInside in
            if isInside {
                isShiftDown = NSEvent.modifierFlags.contains(.shift)
                monitor = monitor ?? NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { event in
                    isShiftDown = event.modifierFlags.contains(.shift)
                    return event
                }
            } else {
                stopWatching()
            }
        }
        .onDisappear(perform: stopWatching)
    }

    private func stopWatching() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        isShiftDown = false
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
    var symbol: String {
        switch self {
        case .container: "shippingbox"
        case .vm: "macwindow"
        case .mac: "laptopcomputer"
        }
    }
}
