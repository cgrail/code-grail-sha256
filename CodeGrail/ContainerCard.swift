import Charts
import SwiftUI
import WorkspaceCore

/// The container of a worktree in the overview: its status, **Restart**, graphs of its CPU and memory use,
/// and the data it received and sent today. **Use a Container** off runs VS Code and the terminal on the Mac.
struct ContainerCard: View {
    @Environment(\.theme) private var theme
    @Environment(AppModel.self) private var model
    let target: EditorTarget

    var body: some View {
        let session = model.sessions[target.path]
        let usesContainer = model.settings.usesContainer(target)
        let projectUsesContainers = model.settings.usesContainers(projectPath: target.projectPath)
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                Image(systemName: usesContainer ? "shippingbox" : "laptopcomputer").foregroundStyle(.secondary)
                Text(usesContainer ? "Container" : "On the Mac").font(.title3.weight(.semibold))
                status(session?.state)
                if let session, usesContainer {
                    Text(session.containerName).font(.callout.monospaced()).foregroundStyle(.secondary)
                        .lineLimit(1).textSelection(.enabled)
                }
                Spacer()
                Toggle("Use a Container", isOn: Binding(get: { usesContainer },
                                                        set: { model.setUsesContainer($0, for: target) }))
                    .toggleStyle(.switch)
                    .disabled(!projectUsesContainers)
                    .help(!projectUsesContainers
                          ? "The switch of the project runs all its folders without a container. Turn it on in the page of the project."
                          : usesContainer
                          ? "Turn off to run VS Code and the terminal on the Mac. Then the firewall and the sandbox of the container do not protect your Mac."
                          : "VS Code and the terminal run on the Mac, without the firewall and the sandbox of a container.")
                Button(session == nil ? "Start" : "Restart", systemImage: "arrow.clockwise") { model.restartEditor(for: target) }
                    .controlSize(.large)
            }
            if usesContainer {
                HStack {
                    Picker("Environment", selection: Binding(
                        get: { model.settings.environment(projectPath: target.projectPath)?.id },
                        set: { model.settings.setEnvironment($0, projectPath: target.projectPath) })) {
                        Text("Default").tag(UUID?.none)
                        ForEach(model.settings.environments) { Text($0.name).tag(Optional($0.id)) }
                    }
                    .fixedSize()
                    .help("The hosts that the containers of all folders of the project can reach. It applies when the container starts again.")
                    SettingsLink { Text("Edit Environments…") }
                }
            }
            // The graphs show as soon as the container has a session; the first stats come some seconds later.
            if let name = session?.containerName, usesContainer {
                Divider()
                usage(name)
            }
            if !usesContainer {
                Divider()
                Label("VS Code, the terminal and all programs in them run on the Mac without a container. They can read and change all your files, and use the network without the firewall.",
                      systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(theme.warning)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .card()
    }

    @ViewBuilder private func usage(_ name: String) -> some View {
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
        let today = model.usage.today[name] ?? ContainerUsage.Traffic()
        HStack(spacing: 16) {
            Text("Today").foregroundStyle(.secondary)
            Label(today.received.formatted(.byteCount(style: .file)), systemImage: "arrow.down")
            Label(today.sent.formatted(.byteCount(style: .file)), systemImage: "arrow.up")
        }
        .monospacedDigit()
        .help("Data that the container received and sent today")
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

    private func status(_ state: EditorState?) -> some View {
        let (text, icon, color): (String, String, Color) = switch state {
        case .starting(let step): (step.label, "hourglass", theme.warning)
        case .running: ("Running", "play.fill", theme.success)
        case .failed(let message): ("Failed: " + message, "exclamationmark.triangle.fill", theme.danger)
        case .missingContainerTool: ("The container tool is missing", "exclamationmark.triangle.fill", theme.danger)
        case nil: ("Stopped", "stop.fill", .secondary)
        }
        return Label { Text(text).lineLimit(1).help(text) } icon: { Image(systemName: icon).imageScale(.small) }
            .fontWeight(.medium)
            .foregroundStyle(color)
            .padding(.horizontal, 10).padding(.vertical, 4)
            .background(color.opacity(0.12), in: Capsule())
    }
}
