import SwiftUI
import WorkspaceCore

/// Buttons above **Changed files** that add common new files, like `.DS_Store` or `node_modules/`, to `.gitignore`.
/// It shows only when such files are among the new files.
struct IgnoreBar: View {
    @Environment(AppModel.self) private var model
    let files: [ChangedFile]
    let path: String
    let onChange: () async -> Void

    var body: some View {
        let lines = WorkingChanges.suggestedIgnores(in: files)
        if !lines.isEmpty {
            VStack(spacing: 0) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        Text("Ignore").foregroundStyle(.secondary)
                        ForEach(lines, id: \.self) { line in
                            Button(line) { ignore(line) }
                                .controlSize(.small)
                                .help("Add \(line) to .gitignore")
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                }
                Divider()
            }
            .font(.callout)
        }
    }

    private func ignore(_ line: String) {
        Task {
            do { try WorkingChanges.addToGitignore(line, in: path) } catch { model.errorMessage = error.localizedDescription }
            await onChange()
        }
    }
}
