import SwiftUI
import WorkspaceCore

extension View {
    /// The context menu of a file in **Uncommitted changes**: discard its changes, or let git ignore a new file.
    /// Without `enabled`, for the files of a commit, the file has no menu.
    func changedFileMenu(_ file: ChangedFile, in path: String, enabled: Bool,
                         onChange: @escaping () async -> Void) -> some View {
        modifier(ChangedFileMenu(file: file, path: path, enabled: enabled, onChange: onChange))
    }
}

private struct ChangedFileMenu: ViewModifier {
    @Environment(AppModel.self) private var model
    let file: ChangedFile
    let path: String
    let enabled: Bool
    let onChange: () async -> Void
    @State private var confirmsDiscard = false

    private var name: String { (file.path as NSString).lastPathComponent }

    func body(content: Content) -> some View {
        content
            .contextMenu {
                if enabled { menu }
            }
            .confirmationDialog("Discard the changes of \(name)?", isPresented: $confirmsDiscard) {
                Button(file.status == "?" ? "Delete File" : "Discard Changes", role: .destructive) {
                    run { try await WorkingChanges(runner: model.runner).discard(file, in: path) }
                }
            } message: {
                Text(file.status == "?"
                     ? "Git does not know this file. The app deletes it, and it does not go to the Trash."
                     : "Git puts the file back to the last commit. The changes are lost.")
            }
    }

    @ViewBuilder
    private var menu: some View {
        Button("Discard Changes…", role: .destructive) { confirmsDiscard = true }
        if file.status == "?" {
            Divider()
            Button("Add to .gitignore") { ignore(allWithName: false) }
            Button("Add All Files Named \(name) to .gitignore") { ignore(allWithName: true) }
        }
    }

    private func ignore(allWithName: Bool) {
        run { try WorkingChanges.addToGitignore(WorkingChanges.ignoreLine(for: file.path, allWithName: allWithName), in: path) }
    }

    private func run(_ action: @escaping () async throws -> Void) {
        Task {
            do { try await action() } catch { model.errorMessage = error.localizedDescription }
            await onChange()
        }
    }
}

/// **Discard All Changes…**, a trash button in the title of **Uncommitted changes** and of **Changed files** in **Git**: asks first,
/// then puts all files back to the last commit.
struct DiscardAllButton: View {
    @Environment(AppModel.self) private var model
    let files: [ChangedFile]
    let path: String
    let onChange: () async -> Void
    @State private var confirms = false

    private var newFiles: Int { files.filter { $0.status == "?" }.count }

    var body: some View {
        Button("Discard All Changes…", systemImage: "trash") { confirms = true }
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
            .help("Discard all changes that are not committed")
            .confirmationDialog("Discard the changes of \(files.count == 1 ? "1 file" : "\(files.count) files")?",
                                isPresented: $confirms) {
                Button("Discard All Changes", role: .destructive) {
                    Task {
                        do { try await WorkingChanges(runner: model.runner).discardAll(in: path) } catch {
                            model.errorMessage = error.localizedDescription
                        }
                        await onChange()
                    }
                }
            } message: {
                Text("Git puts all files back to the last commit. The changes are lost."
                     + (newFiles == 0 ? "" : " The app deletes the new files that git does not know, and they do not go to the Trash."))
            }
    }
}
