import SwiftUI
import WorkspaceCore

/// The terminal tabs of one target. They stay alive while they are hidden.
struct TerminalLayer: View {
    @Environment(AppModel.self) private var model
    let path: String
    let isShown: Bool

    var body: some View {
        let terminals = model.terminals
        if let target = model.terminalTarget(path: path) {
            if let tabs = terminals.tabs[path] {
                let onLeft = model.settings.terminalTabsOnLeft
                // One layout for both places, so that the terminals keep their views when the setting changes.
                let layout = onLeft ? AnyLayout(HStackLayout(spacing: 0)) : AnyLayout(VStackLayout(spacing: 0))
                layout {
                    TerminalTabBar(target: target, tabs: tabs, vertical: onLeft)
                    Divider()
                    VStack(spacing: 0) {
                        ZStack {
                            ForEach(tabs.tabs) { tab in
                                let isFront = isShown && tab.id == tabs.selectedID
                                DraggableSplit(axis: .horizontal, ids: tab.columns.map { $0[0].id }) { columnIndex in
                                    let column = tab.columns[columnIndex]
                                    DraggableSplit(axis: .vertical, ids: column.map(\.id)) { row in
                                        paneView(column[row], in: tab, isFront: isFront)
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
                        if !model.commands.top(path: path).isEmpty {
                            Divider()
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack { CommandButtons(target: target) }
                                    .padding(.horizontal, 8).padding(.vertical, 5)
                            }
                            .background(.bar)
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
            ForEach(model.tabs, id: \.self) { view in
                // A dot shows that Claude Code in VS Code or a program in the terminal waits for the user.
                let waits = view == .editor ? model.editorAttention.contains(path)
                    : view == .terminal && model.terminals.asksForAttention(path: path)
                let changed = model.changedFileCounts[path] ?? 0, unpushed = model.branchSyncs[path]?.ahead ?? 0
                Text(view.tabTitle(changedFiles: changed, unpushed: unpushed, in: model.tabs) + (waits ? " ●" : ""))
                    .bold(view.isMarked(changedFiles: changed, unpushed: unpushed))
                    .tag(view)
            }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .help("Show an overview, VS Code, the screen of the VM, a terminal, the git history or the GitHub page of this worktree.")
    }
}

/// Runs one command in the shell on the Mac, on a page, for example an install. The shell stays when the command ends.
struct CommandTerminalBox: View {
    @Environment(AppModel.self) private var model
    let title: String
    let message: String
    let command: String
    let done: () -> Void
    @State private var terminal: TerminalSurfaceView?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(title).font(.headline)
                Spacer()
                Button("Done") {
                    terminal?.close()
                    done()
                }
            }
            Text(message).foregroundStyle(.secondary)
            if let terminal {
                KeptAliveView(view: terminal, takesFocus: true)
                    .frame(height: 320)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
            }
        }
        .onAppear { terminal = TerminalSurfaceView(typing: command, in: model.macTerminal?.id ?? "/bin/zsh") }
    }
}
