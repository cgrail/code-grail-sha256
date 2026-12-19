import Charts
import SwiftUI
import WorkspaceCore

/// The container of a worktree in the overview: its status, **Restart** and tiles for its resource use.
struct ContainerCard: View {
    @Environment(AppModel.self) private var model
    let target: EditorTarget
    /// The connections that the firewall blocked, or `nil` when the firewall is off.
    let blocked: Int?

    var body: some View {
        let session = model.sessions[target.path]
        VStack(alignment: .leading, spacing: 20) {
            HStack(spacing: 12) {
                status(session?.state)
                if let session {
                    HStack(spacing: 6) {
                        Text(session.containerName).textSelection(.enabled)
                        CopyButton(text: session.containerName)
                    }
                    .chip()
                }
                Spacer()
                Button(session == nil ? "Start" : "Restart", systemImage: "arrow.clockwise") { model.restartEditor(for: target) }
            }
            .controlSize(.large)
            // The tiles show as soon as the container has a session; the first stats come some seconds later.
            if let name = session?.containerName {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 190), spacing: 16)], spacing: 16) {
                    tiles(name)
                }
            }
        }
        .card()
    }

    @ViewBuilder private func tiles(_ name: String) -> some View {
        let samples = model.usage.samples[name] ?? []
        let stats = samples.last
        VStack(alignment: .leading) {
            heading("CPU Usage", systemImage: "cpu")
            Spacer(minLength: 12)
            HStack(alignment: .bottom) {
                Text(stats?.cpu.formatted(.percent.precision(.fractionLength(0...1))) ?? "Loading…").font(.title.weight(.semibold))
                Spacer()
                bars(samples.suffix(12).map(\.cpu), maximum: max(samples.map(\.cpu).max() ?? 0, 0.1))
            }
        }
        .tile()
        .help("CPU use in the last minutes, where 100% is one full CPU")

        VStack(alignment: .leading) {
            let limit = max(stats?.memoryLimitBytes ?? 0, 1)
            let fraction = Double(stats?.memoryBytes ?? 0) / Double(limit)
            HStack {
                Text("Memory")
                Spacer()
                if stats != nil { Text(fraction, format: .percent.precision(.fractionLength(0))) }
            }
            .foregroundStyle(.secondary)
            Spacer(minLength: 12)
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(stats.map { $0.memoryBytes.formatted(.byteCount(style: .memory)) } ?? "Loading…").font(.title.weight(.semibold))
                if stats != nil { Text("of " + limit.formatted(.byteCount(style: .memory))).foregroundStyle(.secondary) }
            }
            ProgressView(value: min(fraction, 1))
        }
        .tile()
        .help("Memory use of the container")

        VStack(alignment: .leading) {
            let today = model.usage.today[name] ?? ContainerUsage.Traffic()
            heading("Network Today", systemImage: "globe")
            Spacer(minLength: 12)
            HStack(spacing: 16) {
                traffic("Down", systemImage: "arrow.down", bytes: today.received, color: .green)
                Divider().frame(height: 36)
                traffic("Up", systemImage: "arrow.up", bytes: today.sent, color: .blue)
            }
        }
        .tile()
        .help("Data that the container received and sent today")

        if let blocked {
            let color: Color = blocked > 0 ? .red : .secondary
            VStack(alignment: .leading) {
                HStack {
                    Text("Firewall")
                    Spacer()
                    Button { model.terminals.showNetwork(path: target.path, default: model.settings.defaultView) } label: {
                        HStack(spacing: 2) { Text("Inspect"); Image(systemName: "chevron.right") }
                    }
                    .buttonStyle(.borderless)
                    .help("Show the network log")
                }
                Spacer(minLength: 12)
                Label("\(blocked) blocked", systemImage: "xmark.shield").font(.title.weight(.semibold))
            }
            .foregroundStyle(color)
            .tile(color)
            .help("Connections that the firewall blocked")
        }
    }

    private func heading(_ title: String, systemImage: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            Image(systemName: systemImage)
        }
        .foregroundStyle(.secondary)
    }

    private func traffic(_ title: String, systemImage: String, bytes: Int64, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(title, systemImage: systemImage).font(.caption).foregroundStyle(color)
            Text(bytes.formatted(.byteCount(style: .file))).font(.title3.monospacedDigit().weight(.semibold))
        }
    }

    /// Small bars of the recent samples, from 0 to `maximum`. The newest bar is at the right and has the full color.
    private func bars(_ values: [Double], maximum: Double) -> some View {
        Chart(Array(values.enumerated()), id: \.offset) { sample in
            BarMark(x: .value("Sample", sample.offset), y: .value("Use", sample.element), width: 5)
                .foregroundStyle(.tint.opacity(sample.offset == values.count - 1 ? 1 : 0.45))
                .clipShape(Capsule())
        }
        .chartXScale(domain: -1...12)
        .chartYScale(domain: 0...maximum)
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        .frame(width: 84, height: 32)
    }

    private func status(_ state: EditorState?) -> some View {
        let (text, icon, color): (String, String, Color) = switch state {
        case .starting(let step): (step.label, "hourglass", .orange)
        case .running: ("Running", "circle.fill", .green)
        case .failed(let message): ("Failed: " + message, "exclamationmark.triangle.fill", .red)
        case .missingContainerTool: ("The container tool is missing", "exclamationmark.triangle.fill", .red)
        case nil: ("Stopped", "stop.circle", .secondary)
        }
        return Label { Text(text).lineLimit(1).help(text) } icon: { Image(systemName: icon).imageScale(.small) }
            .fontWeight(.medium)
            .foregroundStyle(color)
            .padding(.horizontal, 12).padding(.vertical, 6)
            .background(color.opacity(0.12), in: Capsule())
    }
}
