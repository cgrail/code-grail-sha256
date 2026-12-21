import AppKit
import SwiftUI
import WorkspaceCore

/// Shows the steps of a start and a small live log. The log can fill the editor area.
struct StartingView: View {
    let step: StartStep
    let session: EditorSession
    var image = VMImage.standard
    @AppStorage("expandsStartLog") private var isExpanded = false
    private var isVM: Bool { TartVM.isVM(session.containerName) }

    var body: some View {
        VStack(spacing: 16) {
            if !isExpanded {
                Spacer(minLength: 0)
                Image(systemName: isVM ? "macwindow" : "shippingbox")
                    .font(.system(size: 44))
                    .foregroundStyle(.tint)
                    .symbolEffect(.pulse)
                Text(isVM ? "Setting Up the VM" : "Setting Up the Container").font(.title2.weight(.semibold))
                StartStepList(current: step, vm: isVM, image: image)
            }
            HStack(spacing: 12) {
                if isExpanded { Text(step.label(vm: isVM)).font(.headline) }
                TimelineView(.periodic(from: session.startedAt, by: 1)) { context in
                    Text(StartLog.elapsedText(seconds: context.date.timeIntervalSince(session.startedAt)))
                        .monospacedDigit()
                }
                Text(session.log.lastLine)
                    .font(.caption.monospaced())
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer()
                CopyLogButton(log: session.log.text)
                Button {
                    isExpanded.toggle()
                } label: {
                    Label(isExpanded ? "Make Log Small" : "Make Log Large",
                          systemImage: isExpanded ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right")
                }
            }
            .foregroundStyle(.secondary)
            .frame(maxWidth: isExpanded ? .infinity : 820)
            // The same LogTerminal in both sizes, so that its terminal does not start again.
            LogTerminal(path: session.logPath, height: isExpanded ? nil : 160)
                .opacity(isExpanded ? 1 : 0.85)
            if !isExpanded { Spacer(minLength: 0) }
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.background)
        .animation(.smooth, value: isExpanded)
        .animation(.smooth, value: step)
    }
}

/// All steps of a start: done steps get a check mark, the next steps are dim.
private struct StartStepList: View {
    @Environment(\.theme) private var theme
    let current: StartStep
    let vm: Bool
    let image: VMImage

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(StartStep.allCases, id: \.self) { step in
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    ZStack {
                        if step == current {
                            ProgressView().controlSize(.small)
                        } else {
                            Image(systemName: step.rawValue < current.rawValue ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(step.rawValue < current.rawValue ? theme.success : Color.secondary)
                                .transition(.scale.combined(with: .opacity))
                        }
                    }
                    .frame(width: 18)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(step.title(vm: vm)).fontWeight(step == current ? .semibold : .regular)
                        if step == current, !step.detail(vm: vm, image: image).isEmpty {
                            Text(step.detail(vm: vm, image: image)).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
                .opacity(step.rawValue > current.rawValue ? 0.45 : 1)
            }
        }
    }
}

/// Shows why a start failed, with the log open.
struct StartFailedView: View {
    @Environment(AppModel.self) private var model
    let message: String
    let session: EditorSession
    let tryAgain: () -> Void

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle").font(.largeTitle).foregroundStyle(.secondary)
            Text("The Editor Did Not Start").font(.headline)
            Text(message).font(.callout.monospaced()).textSelection(.enabled).multilineTextAlignment(.center)
            HStack {
                Button("Try Again", action: tryAgain)
                Button("Ask Claude…") {
                    model.askClaude(problem: "The editor did not start: " + message, logPath: session.logPath)
                }
                CopyLogButton(log: session.log.text)
            }
            LogTerminal(path: session.logPath)
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.background)
    }
}

struct LogControls: View {
    let log: String
    @Binding var showsLog: Bool

    var body: some View {
        HStack {
            Button(showsLog ? "Hide Log" : "Show Log") { showsLog.toggle() }
            CopyLogButton(log: log)
        }
    }
}

struct CopyLogButton: View {
    let log: String

    var body: some View {
        Button("Copy Log") {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(log, forType: .string)
        }
        .disabled(log.isEmpty)
    }
}
