import SwiftUI
import WorkspaceCore

/// **Clone a Repository** on **Home**: a field for the address of a repository on any git host.
struct CloneAddressCard: View {
    @Environment(AppModel.self) private var model
    @State private var address = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            CardHeader("Clone a Repository", systemImage: "arrow.down.circle") { EmptyView() }
            HStack(spacing: 12) {
                TextField("Address", text: $address, prompt: Text("Address of the repository"))
                    .textFieldStyle(.roundedBorder)
                    .labelsHidden()
                    .onSubmit(open)
                Button("Clone…", action: open)
                    .disabled(address.isEmpty)
                    .help("Show the options of the new project")
            }
        }
        .card()
    }

    private func open() {
        guard !address.isEmpty else { return }
        guard let link = RepositoryLink(address: address) else {
            return model.errorMessage = "This is not the address of a repository. Open the repository in the browser and copy its address. An address with a password does not work."
        }
        model.open(link, ownFolder: true)
    }
}
