import WorkspaceCore

/// The git token and the git name for the containers. Both come from the GitHub CLI sign-in.
extension AppModel {
    func gitToken() async -> String? { await gitHub.signInToken() }

    /// The git name and email of the Mac. The name of the GitHub profile wins,
    /// because in enterprise setups the git name is often only the login.
    func gitIdentity() async -> GitIdentity? {
        guard let identity = await containers.gitIdentity() else { return nil }
        guard let name = await gitHub.profileName() else { return identity }
        return GitIdentity(name: name, email: identity.email)
    }
}
