import SwiftUI
import WorkspaceCore

/// **New Group** and **Edit Group**, a sub view: a name, and a folder or more of each project. The group opens them together
/// in one container, one VS Code window and one terminal.
struct NewGroupView: View {
    @Environment(\.theme) private var theme
    @Environment(AppModel.self) private var model
    @State private var name: String
    @State private var paths: [String]
    private let group: FolderGroup

    init(group: FolderGroup) {
        self.group = group
        _name = State(initialValue: group.name)
        _paths = State(initialValue: group.paths)
    }

    private var isNew: Bool { !model.settings.groups.contains { $0.id == group.id } }

    private var nameError: String? {
        name.isEmpty ? nil : FolderGroup.nameError(name, existing: model.settings.groups.filter { $0.id != group.id })
    }

    var body: some View {
        GeometryReader { geometry in
            Form {
                Section {
                    TextField("Name", text: $name, prompt: Text("Services"))
                    if let nameError {
                        Text(nameError).foregroundStyle(theme.danger).font(.callout)
                    }
                } header: {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(isNew ? "New Group" : "Edit Group").font(.title2.weight(.semibold))
                        Text("A group opens folders of different projects in one container, one VS Code window and one terminal. For example, Claude Code can then search all of them. Commit the changes in the folder of each project.")
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                ForEach(model.snapshot?.projects ?? []) { project in
                    Section(project.name) {
                        ForEach([project.mainCheckout] + project.worktrees) { folder in
                            Toggle(isOn: Binding(get: { paths.contains(folder.path) },
                                                 set: { isOn in
                                                     paths.removeAll { $0 == folder.path }
                                                     if isOn { paths.append(folder.path) }
                                                 })) {
                                Text(folder.kind == .mainCheckout ? "\(folder.name) (main checkout)" : folder.name)
                                if let branch = folder.branch { Text(branch) }
                            }
                        }
                    }
                }
                Section {
                } footer: {
                    HStack {
                        Text(paths.count == 1 ? "1 folder" : "\(paths.count) folders").foregroundStyle(.secondary)
                        Spacer()
                        Button(isNew ? "Create" : "Save") { model.saveGroup(group, name: name, paths: paths) }
                            .keyboardShortcut(.defaultAction)
                            .disabled(name.isEmpty || nameError != nil || paths.isEmpty)
                    }
                }
            }
            .formStyle(.grouped)
            // The form fills the page, so the scroll bar is at its edge. The margins keep the rows 680 points wide.
            .contentMargins(.horizontal, max(0, (geometry.size.width - 680) / 2), for: .scrollContent)
        }
        .background(theme.page)
    }
}
