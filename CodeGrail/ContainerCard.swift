import Charts
import SwiftUI
import WorkspaceCore

/// The container or VM of a worktree in the overview: its status, **Start** or **Stop**, **Delete…**, graphs of its CPU and memory use, the memory setting,
/// the data it received and sent today, and its disk. The **Sandbox** card above it selects the container, the VM or the Mac.
struct ContainerCard: View {
    @Environment(\.theme) private var theme
    @Environment(AppModel.self) private var model
    let target: EditorTarget
    @State private var disk: VMDisk?
    @State private var containerBytes: Int64?
    @State private var confirmsDelete = false

    var body: some View {
        let session = model.sessions[target.path]
        let runtime = model.settings.runtime(target)
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                Image(systemName: TerminalProfile.sandbox(runtime, macShells: []).symbol).foregroundStyle(.secondary)
                Text(runtime == .mac ? "On the Mac" : runtime.title).font(.title3.weight(.semibold))
                status(session?.state, vm: runtime == .vm)
                if let session, runtime != .mac {
                    Text(session.containerName).font(.callout.monospaced()).foregroundStyle(.secondary)
                        .lineLimit(1).textSelection(.enabled)
                }
                Spacer()
                buttons(session, runtime: runtime)
            }
            if let session { problem(session) }
            // The graphs show as soon as the container has a session; the first stats come some seconds later.
            if let name = session?.containerName, runtime != .mac {
                Divider()
                usage(name, sandbox: runtime == .vm ? "VM" : "container")
            }
            // Without graphs, the memory setting still shows, so that the user can change it before a start.
            if session == nil, runtime != .mac {
                Divider()
                memory
            }
            if runtime == .mac {
                Divider()
                Label("VS Code, the terminal and all programs in them run on the Mac without a container. They can read and change all your files, and use the network without the firewall.",
                      systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(theme.warning)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .card()
        .task(id: session.map { "\($0.containerName) \($0.state)" }) {
            guard let name = session?.containerName, runtime != .mac else { return (disk, containerBytes) = (nil, nil) }
            // The disk grows while the programs run.
            while !Task.isCancelled {
                if TartVM.isVM(name) {
                    (disk, containerBytes) = (await model.vms.disk(name: name), nil)
                } else {
                    (disk, containerBytes) = (nil, await DiskUsage(runner: model.runner).containerBytes(of: target))
                }
                try? await Task.sleep(for: .seconds(30))
            }
        }
    }

    /// **Stop** while it starts or runs, else **Start**. The Mac has nothing to delete.
    @ViewBuilder private func buttons(_ session: EditorSession?, runtime: FolderRuntime) -> some View {
        let name = switch runtime {
        case .mac: "VS Code"
        case .container: "the container"
        case .vm: "the VM"
        }
        Group {
            if let session, !model.isFailed(session.state) {
                Button("Stop", systemImage: "stop.fill") { Task { await model.stopEditor(for: target) } }
                    .help("Stop \(name) and the programs in it. VS Code keeps its open files for the next start.")
            } else {
                Button("Start", systemImage: "play.fill") { model.restartEditor(for: target) }
                    .help("Start \(name)")
            }
            if runtime != .mac {
                Button("Delete…", systemImage: "trash", role: .destructive) { confirmsDelete = true }
                    .help("Stop \(name) and delete its data")
            }
        }
        .controlSize(.large)
        .confirmationDialog("Delete \(name) of \(target.name)?", isPresented: $confirmsDelete) {
            Button(runtime == .vm ? "Delete VM" : "Delete Container", role: .destructive) {
                Task { await model.deleteSandbox(of: target) }
            }
        } message: {
            Text((runtime == .vm ? "The disk of the VM goes, with all tools and files that are only in the VM. " : "")
                 + "The programs in it stop. VS Code loses the open files, the layout and the terminal history. Your folder stays. The next start makes a new \(runtime == .vm ? "VM" : "container").")
        }
    }

    @ViewBuilder private func usage(_ name: String, sandbox: String) -> some View {
        let samples = model.usage.samples[name] ?? []
        let stats = samples.last
        HStack(alignment: .top, spacing: 20) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("CPU").foregroundStyle(.secondary)
                    Spacer()
                    Text(stats?.cpu.formatted(.percent.precision(.fractionLength(0...1))) ?? "Loading…").fontWeight(.medium)
                }
                graph(samples.map(\.cpu), maximum: max(samples.map(\.cpu).max() ?? 0, 0.1), color: theme.accent)
            }
            .help("CPU use in the last minutes, where 100% is one full CPU")
            Divider()
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 4) {
                    Text("Memory").foregroundStyle(.secondary)
                    Spacer()
                    if let stats {
                        Text(stats.memoryBytes.formatted(.byteCount(style: .memory))).fontWeight(.medium)
                        Text("of " + stats.memoryLimitBytes.formatted(.byteCount(style: .memory))).foregroundStyle(.secondary)
                    } else {
                        Text("Loading…")
                    }
                }
                graph(samples.map { Double($0.memoryBytes) }, maximum: Double(max(stats?.memoryLimitBytes ?? 1, 1)), color: theme.second)
            }
            .help("Memory use in the last minutes")
        }
        .monospacedDigit()
        if stats?.memoryIsNearlyFull == true { moreMemory(sandbox: sandbox) }
        let today = model.usage.today[name] ?? ContainerUsage.Traffic()
        // The same two columns as the graphs: 41 is the two gaps and the divider between them.
        HStack(alignment: .firstTextBaseline, spacing: 41) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 16) {
                    Text("Today").foregroundStyle(.secondary)
                    Label(today.received.formatted(.byteCount(style: .file)), systemImage: "arrow.down")
                    Label(today.sent.formatted(.byteCount(style: .file)), systemImage: "arrow.up")
                }
                .help("Data that the \(sandbox) received and sent today")
                if let containerBytes {
                    HStack(spacing: 16) {
                        Text("Disk").foregroundStyle(.secondary)
                        Text(containerBytes.formatted(.byteCount(style: .file))).fontWeight(.medium)
                    }
                    .help("Size of the container: its Linux system with the installed programs, and the data of VS Code. Your folder is not in it.")
                }
                if let disk {
                    HStack(spacing: 16) {
                        Text("Disk").foregroundStyle(.secondary)
                        Text(disk.usedBytes.formatted(.byteCount(style: .file))).fontWeight(.medium)
                            .help("Space that the disk of the VM uses on the Mac")
                        Text("of " + disk.sizeBytes.formatted(.byteCount(style: .file))).foregroundStyle(.secondary)
                            .help("Size of the disk in the VM")
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            memory.frame(maxWidth: .infinity)
        }
        .monospacedDigit()
    }

    /// The memory of the containers and VMs of the project.
    private var memory: some View {
        Stepper("Memory: \(model.settings.memoryGB(projectPath: target.projectPath)) GB",
                value: Binding(get: { model.settings.memoryGB(projectPath: target.projectPath) },
                               set: { model.settings.setMemoryGB($0, projectPath: target.projectPath) }),
                in: AppSettings.memoryRangeGB)
            .help("The memory of each container and VM of the project. A container or VM gets it when it starts again.")
    }

    /// The programs use 90% or more of the memory: a button gives the project more and starts the container or VM again.
    private func moreMemory(sandbox: String) -> some View {
        let memory = model.settings.memoryGB(projectPath: target.projectPath) + AppSettings.memoryStepGB
        return HStack(spacing: 12) {
            Label("The memory of the \(sandbox) is nearly full.", systemImage: "memorychip")
                .foregroundStyle(theme.warning)
            Spacer()
            Button("Add \(AppSettings.memoryStepGB) GB and Restart", systemImage: "plus") {
                model.settings.setMemoryGB(memory, projectPath: target.projectPath)
                model.restartEditor(for: target)
            }
            .disabled(memory > AppSettings.memoryRangeGB.upperBound)
            .help("Gives each \(sandbox) of the project \(memory) GB. The programs in this \(sandbox) stop, and it starts again.")
        }
    }

    /// A line graph of the recent samples, from 0 to `maximum`, with a dot at the newest sample on the right.
    private func graph(_ values: [Double], maximum: Double, color: Color) -> some View {
        Chart(Array(values.enumerated()), id: \.offset) { sample in
            let x = ContainerUsage.sampleCount - values.count + sample.offset
            AreaMark(x: .value("Sample", x), y: .value("Use", sample.element))
                .foregroundStyle(LinearGradient(colors: [color.opacity(0.25), color.opacity(0)], startPoint: .top, endPoint: .bottom))
                .interpolationMethod(.catmullRom)
            LineMark(x: .value("Sample", x), y: .value("Use", sample.element))
                .foregroundStyle(color)
                .lineStyle(StrokeStyle(lineWidth: 2))
                .interpolationMethod(.catmullRom)
            if sample.offset == values.count - 1 {
                PointMark(x: .value("Sample", x), y: .value("Use", sample.element))
                    .foregroundStyle(color)
                    .symbolSize(40)
            }
        }
        .chartXScale(domain: 0...(ContainerUsage.sampleCount - 1))
        .chartYScale(domain: 0...maximum)
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        .frame(height: 56)
    }

    /// What the user can do when the start failed: a short text and buttons that fix it or show more.
    @ViewBuilder private func problem(_ session: EditorSession) -> some View {
        switch session.state {
        case .failed(let message):
            fix(message) {
                Button("Show Log") { model.terminals.pickedViews[target.path] = .editor }
                    .help("Show the log of the start in place of VS Code")
                Button("Ask Claude…") {
                    model.askClaude(problem: "The editor did not start: " + message, logPath: session.logPath)
                }
            }
        case .starting, .running, .missingContainerTool, .missingTart, .macFirewallBlocks:
            // For a missing tool, the Sandbox card above shows what to do.
            EmptyView()
        }
    }

    private func fix(_ text: String, @ViewBuilder actions: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Divider()
            Text(text)
                .foregroundStyle(.secondary)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                actions()
                Button("Try Again", systemImage: "arrow.clockwise") { model.restartEditor(for: target) }
            }
        }
    }

    private func status(_ state: EditorState?, vm: Bool) -> some View {
        let (text, icon, color): (String, String, Color) = switch state {
        case .starting(let step): (step.label(vm: vm), "hourglass", theme.warning)
        case .running: ("Running", "play.fill", theme.success)
        case .failed(let message): ("Failed: " + message, "exclamationmark.triangle.fill", theme.danger)
        case .missingContainerTool: ("The container tool is missing", "exclamationmark.triangle.fill", theme.danger)
        case .missingTart: ("Tart is missing", "exclamationmark.triangle.fill", theme.danger)
        case .macFirewallBlocks: ("The firewall of the Mac blocks the VM", "exclamationmark.triangle.fill", theme.danger)
        case nil: ("Stopped", "stop.fill", .secondary)
        }
        return Label { Text(text).lineLimit(1).help(text) } icon: { Image(systemName: icon).imageScale(.small) }
            .fontWeight(.medium)
            .foregroundStyle(color)
            .padding(.horizontal, 10).padding(.vertical, 4)
            .background(color.opacity(0.12), in: Capsule())
    }
}
