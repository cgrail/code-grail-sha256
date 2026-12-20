import SwiftUI
import WorkspaceCore

/// The terminal tabs of one target. They stay alive while they are hidden.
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
                        ForEach(tabs.tabs) { tab in
                            let isFront = isShown && tab.id == tabs.selectedID
                            // Equal sizes, like a 50/50 split for two shells.
                            HStack(spacing: 0) {
                                ForEach(tab.columns, id: \.[0].id) { column in
                                    if column[0].id != tab.columns.first?.first?.id { Divider() }
                                    VStack(spacing: 0) {
                                        ForEach(column) { pane in
                                            if pane.id != column.first?.id { Divider() }
                                            paneView(pane, in: tab, isFront: isFront)
                                        }
                                    }
                                }
                            }
                            .opacity(isFront ? 1 : 0)
                            .allowsHitTesting(isFront)
                        }
                        if tabs.tabs.isEmpty {
                            ContentUnavailableView {
                                Label("No Terminal", systemImage: "terminal")
                            } actions: {
                                Button("New Terminal") { terminals.open(model.defaultTerminal, for: target) }
                            }
                        }
                    }
                }
                .background(.background)
                .opacity(isShown ? 1 : 0)
                .allowsHitTesting(isShown)
            } else if isShown {
                // The first view of the terminal opens a tab with the default profile.
                Color.clear.onAppear { terminals.open(model.defaultTerminal, for: target) }
            }
        }
    }

    private func paneView(_ pane: TerminalPane, in tab: TerminalTabs<TerminalPane>.Tab, isFront: Bool) -> some View {
        VStack(spacing: 0) {
            if tab.panes.count > 1 {
                PaneHeader(pane: pane) { model.terminals.close(paneID: pane.id, path: path) }
            }
            KeptAliveView(view: pane.view, takesFocus: isFront && pane.id == tab.panes.last?.id)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// The name of one shell in a split tab, with a button that closes it.
struct PaneHeader: View {
    let pane: TerminalPane
    let close: () -> Void

    var body: some View {
        HStack {
            Label(pane.profile.title, systemImage: pane.profile.symbol)
            Spacer()
            Button(action: close) {
                Image(systemName: "xmark")
            }
            .buttonStyle(.borderless)
            .help("End this shell and close it.")
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(.bar)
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
