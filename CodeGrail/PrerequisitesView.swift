import SwiftUI
import WorkspaceCore

/// **Before You Start**, a sub view: shows which tools the Mac has and installs the missing ones in a terminal on the page.
struct PrerequisitesView: View {
    @Environment(\.theme) private var theme
    @Environment(AppModel.self) private var model
    @State private var installing: Prerequisite?
    @State private var isChecking = false

    private var missingRequired: Bool { model.prerequisites.contains { $0.isRequired && !$0.isMet } }

    var body: some View {
        CardPage {
            VStack(alignment: .leading, spacing: 16) {
                Text("Before You Start").font(.title2.weight(.semibold))
                Text(missingRequired
                     ? "Install the required items before you open a project. The optional items are for some features only."
                     : "Your Mac has all required items. The optional items are for some features only.")
                    .foregroundStyle(.secondary)
                VStack(spacing: 0) {
                    ForEach(model.prerequisites) { prerequisite in
                        row(prerequisite)
                        if prerequisite.id != model.prerequisites.last?.id { Divider() }
                    }
                }
                .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 8))
                HStack {
                    Button {
                        recheck()
                    } label: {
                        if isChecking { ProgressView().controlSize(.small) } else { Text("Check Again") }
                    }
                    .disabled(isChecking)
                    Spacer()
                    Button("Continue") { model.showsPrerequisites = false }
                        .keyboardShortcut(.defaultAction)
                        .disabled(installing != nil)
                }
                if let installing {
                    CommandTerminalBox(title: "Install \(installing.title)",
                                       message: "The terminal runs the install on your Mac. Answer its questions, then click Done.",
                                       command: installing.setupCommand ?? "") {
                        self.installing = nil
                        recheck()
                    }
                    .id(installing.id)
                }
            }
            .frame(maxWidth: 680)
        }
    }

    private func row(_ prerequisite: Prerequisite) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: prerequisite.isMet ? "checkmark.circle.fill"
                  : prerequisite.isRequired ? "xmark.circle.fill" : "exclamationmark.circle.fill")
                .foregroundStyle(prerequisite.isMet ? theme.success : prerequisite.isRequired ? theme.danger : theme.warning)
                .font(.title3)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(prerequisite.title).fontWeight(.medium)
                    Text(prerequisite.isRequired ? "Required" : "Optional")
                        .font(.caption).foregroundStyle(.secondary)
                }
                if !prerequisite.isMet {
                    Text(prerequisite.help).font(.callout).foregroundStyle(.secondary)
                        .textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer()
            if !prerequisite.isMet {
                if let url = prerequisite.downloadURL {
                    Link("Download", destination: url)
                } else if prerequisite.setupCommand != nil {
                    Button("Install") { installing = prerequisite }
                }
            }
        }
        .padding(10)
    }

    private func recheck() {
        isChecking = true
        Task {
            await model.checkPrerequisites()
            isChecking = false
        }
    }
}
