import SwiftUI
import WorkspaceCore

/// The terminal tabs of one running target. They stay alive while they are hidden.
struct TerminalLayer: View {
    @Environment(AppModel.self) private var model
    let path: String
    let isShown: Bool

    var body: some View {
        let terminals = model.terminals
        if let target = model.snapshot?.target(withPath: path) {
            if let tabs = terminals.tabs[path] {
                VStack(spacing: 0) {
                    TerminalTabBar(target: target, tabs: tabs)
                    Divider()
                    ZStack {
                        ForEach(tabs) { tab in
                            let isFront = isShown && tab.id == terminals.selectedTabs[path]
                            KeptAliveView(view: tab.view, takesFocus: isFront)
                                .opacity(isFront ? 1 : 0)
                                .allowsHitTesting(isFront)
                        }
                        if tabs.isEmpty {
                            ContentUnavailableView {
                                Label("No Terminal", systemImage: "terminal")
                            } actions: {
                                Button("New Container Terminal") { terminals.open(.container, for: target) }
                                Button("New Mac Terminal") { terminals.open(.mac, for: target) }
                            }
                        }
                    }
                }
                .background(.background)
                .opacity(isShown ? 1 : 0)
                .allowsHitTesting(isShown)
            } else if isShown {
                // The first view of the terminal opens a container tab.
                Color.clear.onAppear { terminals.open(.container, for: target) }
            }
        }
    }
}

/// The tabs of the terminal view, and **+** to open a new tab in the container or on the Mac.
struct TerminalTabBar: View {
    @Environment(AppModel.self) private var model
    let target: EditorTarget
    let tabs: [TerminalTab]

    var body: some View {
        let terminals = model.terminals
        HStack(spacing: 2) {
            ForEach(tabs) { tab in
                let isSelected = tab.id == terminals.selectedTabs[target.path]
                HStack(spacing: 6) {
                    Label(tab.place.title, systemImage: tab.place == .container ? "shippingbox" : "laptopcomputer")
                    Button { terminals.close(tabID: tab.id, path: target.path) } label: {
                        Image(systemName: "xmark").font(.caption2)
                    }
                    .buttonStyle(.plain)
                    .help("End the shell and close the tab.")
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(isSelected ? AnyShapeStyle(.quaternary) : AnyShapeStyle(.clear), in: RoundedRectangle(cornerRadius: 6))
                .contentShape(Rectangle())
                .onTapGesture { terminals.selectedTabs[target.path] = tab.id }
            }
            Menu {
                Button("New Container Terminal") { terminals.open(.container, for: target) }
                Button("New Mac Terminal") { terminals.open(.mac, for: target) }
            } label: {
                Image(systemName: "plus")
            } primaryAction: {
                terminals.open(.container, for: target)
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .help("Open a new terminal in the container. Open the menu for a terminal on the Mac.")
            Spacer()
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
    }
}

/// Switches the selected target between the overview, the editor and the terminal.
/// The network log is not always needed, so it opens from the View menu and the overview.
struct WorkViewPicker: View {
    @Environment(AppModel.self) private var model
    let path: String

    var body: some View {
        Picker("View", selection: Binding(
            get: { model.terminals.shownView(for: path, default: model.settings.defaultView) },
            set: { model.terminals.pickedViews[path] = $0 })) {
            ForEach([.overview] + WorkView.openable + [.history, .github], id: \.self) { Text($0.title).tag($0) }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .help("Show an overview, VS Code, a terminal, the git history or the GitHub page of this worktree.")
    }
}

/// A question for Claude Code on the Mac, shown in a `CommandTerminalSheet`.
struct ClaudeQuestion: Identifiable {
    let id = UUID()
    let prompt: String
}

/// Runs one command on the Mac in a terminal, for example an install.
struct CommandTerminalSheet: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    let message: String
    let command: String
    let done: () -> Void
    @State private var terminal: TerminalSurfaceView?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.headline)
            Text(message).foregroundStyle(.secondary)
            if let terminal {
                KeptAliveView(view: terminal, takesFocus: true)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
            }
            HStack {
                Spacer()
                Button("Done") {
                    terminal?.close()
                    dismiss()
                    done()
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding()
        .frame(width: 720, height: 460)
        .onAppear { terminal = TerminalSurfaceView(command: command) }
    }
}
