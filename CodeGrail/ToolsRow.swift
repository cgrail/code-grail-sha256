import SwiftUI
import WorkspaceCore

/// **Tools** in the **Sandbox** card: the versions of Node.js, pnpm, Python, Java, Maven and Gradle in the containers of the project.
struct ToolsRow: View {
    @Environment(AppModel.self) private var model
    let projectPath: String
    /// The folder with the version files.
    let folderPath: String
    @State private var detected: [ToolVersion] = []

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: "wrench.and.screwdriver").foregroundStyle(.secondary)
            Text("Tools").foregroundStyle(.secondary)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 300), alignment: .leading)], alignment: .leading, spacing: 8) {
                ForEach(DevTool.allCases) { picker($0) }
            }
        }
        .help("The app installs these versions in the image of the containers. A change starts a container that runs again.")
        .task(id: folderPath) { detected = ToolDetection.versions(in: folderPath) }
    }

    private func picker(_ tool: DevTool) -> some View {
        Picker(tool.title, selection: Binding(get: { model.settings.toolChoice(tool, projectPath: projectPath) },
                                              set: { model.setToolChoice($0, for: tool, projectPath: projectPath) })) {
            Text(automatic(tool)).tag(String?.none)
            Divider()
            ForEach(tool.versions, id: \.self) { Text($0).tag(Optional($0)) }
            Text(tool.builtIn).tag(Optional(AppSettings.builtInTool))
        }
        .fixedSize()
    }

    /// For example "Automatic: 20 from .nvmrc".
    private func automatic(_ tool: DevTool) -> String {
        guard let found = detected.first(where: { $0.tool == tool }) else { return "Automatic: " + tool.builtIn }
        return "Automatic: \(found.version)" + (found.source.map { " from " + $0 } ?? "")
    }
}
