import XCTest
@testable import WorkspaceCore

final class FolderGroupTests: XCTestCase {
    private let api = Sample.project("api", worktrees: [Sample.worktree("api-login", project: "api")])
    private let web = Sample.project("web")

    private var group: EditorTarget {
        FolderGroup(name: "All: services", paths: [api.mainCheckout.path, api.worktrees[0].path, web.path, "/gone"])
            .target(root: "/groups", projects: [api, web])
    }

    func testAGroupIsAFolderWithTheFoldersThatExist() {
        XCTAssertEqual(group.path, "/groups/All- services")
        XCTAssertEqual(group.projectPath, group.path, "the group has its own network rules")
        XCTAssertEqual(group.kind, .group)
        XCTAssertEqual(group.members.map(\.path), [api.path, api.worktrees[0].path, web.path])
    }

    func testAGroupMountsItsFolderAndTheFoldersOfItsMembers() {
        XCTAssertEqual(ContainerSpec(target: group, settings: .defaults, hostPort: 1, token: "t", gitIdentity: nil).hostMounts,
                       ["/groups/All- services", api.path, api.worktrees[0].path, web.path],
                       "the .git folder of api is in the folder of api")
    }

    func testAGroupHasNoGitTabs() {
        XCTAssertEqual(WorkView.tabs(isProject: false, group: true), [.overview, .editor, .terminal])
    }

    func testANewGroupNeedsItsOwnFolderName() {
        let existing = [FolderGroup(name: "Services", paths: [])]
        XCTAssertNil(FolderGroup.nameError("Shop", existing: existing))
        XCTAssertNotNil(FolderGroup.nameError(" services ", existing: existing))
        XCTAssertNotNil(FolderGroup.nameError("  ", existing: existing))
        XCTAssertNotNil(FolderGroup.nameError("..", existing: existing))
    }

    func testAnEditedGroupKeepsItsFolder() throws {
        let old = FolderGroup(name: "Services", paths: [api.path])
        let edited = old.edited(name: " Shop ", paths: [web.path]).edited(name: "Store", paths: [web.path])
        XCTAssertEqual(edited.name, "Store")
        XCTAssertEqual(edited.id, old.id)
        let target = edited.target(root: "/groups", projects: [api, web])
        XCTAssertEqual(target.path, "/groups/Services", "the settings and the editor of the group stay")
        XCTAssertEqual(target.members.map(\.path), [web.path])
        XCTAssertNotNil(FolderGroup.nameError("services", existing: [edited]), "the folder name stays in use")
        XCTAssertNotNil(FolderGroup.nameError("store", existing: [edited]))
        let decoded = try JSONDecoder().decode(FolderGroup.self, from: JSONEncoder().encode(edited))
        XCTAssertEqual(decoded, edited)
    }

    func testTwoFoldersWithTheSameNameGetTwoLinks() {
        XCTAssertEqual(FolderGroup.linkNames(["/a/app", "/b/app", "/c/web"]).map(\.name), ["app", "app-2", "web"])
    }

    func testWritesTheLinksAndKeepsOtherFiles() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).path
        defer { try? FileManager.default.removeItem(atPath: root) }
        let target = FolderGroup(name: "g", paths: [api.path]).target(root: root, projects: [api, web])
        try FileManager.default.createDirectory(atPath: target.path, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(atPath: target.path + "/old", withDestinationPath: "/old")
        FileManager.default.createFile(atPath: target.path + "/notes.md", contents: Data())

        try FolderGroup.writeLinks(of: target)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: target.path).sorted(), ["api", "notes.md"])
        XCTAssertEqual(try FileManager.default.destinationOfSymbolicLink(atPath: target.path + "/api"), api.path)
    }

    func testTheSnapshotFindsAGroupByPath() {
        var snapshot = WorkspaceSnapshot(rootPath: Sample.root, projects: [api, web])
        snapshot.groups = [group]
        XCTAssertEqual(snapshot.target(withPath: group.path), group)
        XCTAssertEqual(snapshot.windowTitle(forSelection: group.path).subtitle, "Group")
    }
}
