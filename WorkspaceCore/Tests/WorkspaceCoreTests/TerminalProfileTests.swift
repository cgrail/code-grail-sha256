import XCTest
@testable import WorkspaceCore

final class TerminalProfileTests: XCTestCase {
    func testFishComesFirstThenTheLoginShell() {
        let installed: Set = ["/opt/homebrew/bin/fish", "/bin/zsh", "/bin/bash"]

        let shells = MacShells.available(loginShell: "/bin/bash", isInstalled: installed.contains)

        XCTAssertEqual(shells, ["/opt/homebrew/bin/fish", "/bin/bash", "/bin/zsh"])
    }

    func testWithoutFishTheLoginShellComesFirst() {
        let installed: Set = ["/bin/zsh", "/bin/bash"]

        XCTAssertEqual(MacShells.available(loginShell: "/bin/zsh", isInstalled: installed.contains), ["/bin/zsh", "/bin/bash"])
    }

    func testSavedProfileFallsBackToTheContainerIfTheShellIsGone() {
        let shells = ["/opt/homebrew/bin/fish"]

        XCTAssertEqual(TerminalProfile.saved("/opt/homebrew/bin/fish", macShells: shells), .mac(shell: "/opt/homebrew/bin/fish"))
        XCTAssertEqual(TerminalProfile.saved("/bin/tcsh", macShells: shells), .container)
        XCTAssertEqual(TerminalProfile.saved("container", macShells: shells), .container)
    }

    func testMacButtonUsesTheDefaultIfItIsOnTheMacElseTheFirstShell() {
        let shells = ["/opt/homebrew/bin/fish", "/bin/zsh"]

        XCTAssertEqual(TerminalProfile.mac(default: "/bin/zsh", macShells: shells), .mac(shell: "/bin/zsh"))
        XCTAssertEqual(TerminalProfile.mac(default: "container", macShells: shells), .mac(shell: "/opt/homebrew/bin/fish"))
        XCTAssertNil(TerminalProfile.mac(default: "container", macShells: []))
    }

    func testTitlesAndIDs() {
        XCTAssertEqual(TerminalProfile.container.title, "fish · Container")
        XCTAssertEqual(TerminalProfile.mac(shell: "/bin/zsh").title, "zsh · Mac")
        XCTAssertEqual(TerminalProfile(id: TerminalProfile.mac(shell: "/bin/zsh").id), .mac(shell: "/bin/zsh"))
        XCTAssertTrue(TerminalProfile(id: "container").isContainer)
    }
}

final class TerminalTabsTests: XCTestCase {
    func testSplitAddsAPaneToTheSelectedTab() {
        var tabs = TerminalTabs<String>()
        tabs.add("one", id: "a")
        tabs.add("two", id: "b")

        tabs.split(adding: "three")

        XCTAssertEqual(tabs.tabs.map(\.panes), [["one"], ["two", "three"]])
    }

    func testSplitGoesNextToTheFocusedPaneToTheRightOrDown() {
        var tabs = TerminalTabs<String>()
        tabs.add("a")
        tabs.split(adding: "b")

        tabs.split(adding: "below a", down: true) { $0 == "a" }
        tabs.split(adding: "right of a", nextTo: { $0 == "a" })
        tabs.split(adding: "below b", down: true)

        XCTAssertEqual(tabs.selectedTab?.columns, [["a", "below a"], ["right of a"], ["b", "below b"]])
    }

    func testRemovingTheLastPaneOfAColumnRemovesTheColumn() {
        var tabs = TerminalTabs<String>()
        tabs.add("a")
        tabs.split(adding: "b")
        tabs.split(adding: "c", down: true)

        _ = tabs.removePanes { $0 == "a" }

        XCTAssertEqual(tabs.selectedTab?.columns, [["b", "c"]])
    }

    func testSplitWithoutATabAddsOne() {
        var tabs = TerminalTabs<String>()

        tabs.split(adding: "one")

        XCTAssertEqual(tabs.allPanes, ["one"])
        XCTAssertEqual(tabs.selectedID, tabs.tabs.first?.id)
    }

    func testRemovingPanesKeepsTheOthersAndDropsEmptyTabs() {
        var tabs = TerminalTabs<String>()
        tabs.add("container", id: "a")
        tabs.split(adding: "mac")
        tabs.add("container", id: "b")

        let removed = tabs.removePanes { $0 == "container" }

        XCTAssertEqual(removed, ["container", "container"])
        XCTAssertEqual(tabs.tabs.map(\.id), ["a"])
        XCTAssertEqual(tabs.allPanes, ["mac"])
        XCTAssertEqual(tabs.selectedID, "a")
    }

    func testRemoveTabReturnsItsPanes() {
        var tabs = TerminalTabs<String>()
        tabs.add("one", id: "a")

        XCTAssertEqual(tabs.removeTab("a"), ["one"])
        XCTAssertEqual(tabs.removeTab("a"), [])
        XCTAssertNil(tabs.selectedID)
    }
}
