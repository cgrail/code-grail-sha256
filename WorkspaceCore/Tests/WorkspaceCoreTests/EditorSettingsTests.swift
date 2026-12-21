import XCTest
@testable import WorkspaceCore

final class EditorSettingsTests: XCTestCase {
    func testMergedKeepsTheOtherSettingsAndRemovesTheNullOnes() throws {
        let retro = EditorSettings.values(aiFeatures: false, appearance: .retro)
        let first = try XCTUnwrap(EditorSettings.merged(old: Data(#"{"a":1}"#.utf8), values: retro))
        let settings = try XCTUnwrap(JSONSerialization.jsonObject(with: first) as? [String: Any])
        XCTAssertEqual(settings["a"] as? Int, 1)
        XCTAssertEqual(settings["chat.disableAIFeatures"] as? Bool, true)
        XCTAssertEqual(settings["window.autoDetectColorScheme"] as? Bool, false)
        XCTAssertEqual(settings["workbench.colorTheme"] as? String, "Default Dark Modern")
        XCTAssertEqual((settings["workbench.colorCustomizations"] as? [String: String])?["editor.background"], "#352879")

        let light = EditorSettings.values(aiFeatures: true, appearance: .light)
        let second = try XCTUnwrap(EditorSettings.merged(old: first, values: light))
        XCTAssertEqual(try XCTUnwrap(JSONSerialization.jsonObject(with: second) as? [String: Any]).keys.sorted(),
                       ["a", "window.autoDetectColorScheme"])
        XCTAssertNotNil(EditorSettings.merged(old: nil, values: light))
        XCTAssertNil(EditorSettings.merged(old: Data("// comment".utf8), values: light))
    }

    func testTheSettingsOfTheAppGiveTheValues() {
        var settings = AppSettings.defaults
        settings.editorAssistant = .copilot
        XCTAssertEqual(EditorSettings.json(settings.editorSettings),
                       #"{"chat.disableAIFeatures":null,"window.autoDetectColorScheme":true,"#
                       + #""workbench.colorCustomizations":null,"workbench.colorTheme":null}"#)
    }

    func testTheTerminalStaysDarkUnlessItMatchesTheApp() {
        XCTAssertNil(AppAppearance.light.terminalColors(matchesApp: false, systemDark: false))
        XCTAssertNil(AppAppearance.dark.terminalColors(matchesApp: true, systemDark: false))
        XCTAssertNil(AppAppearance.system.terminalColors(matchesApp: true, systemDark: true))
        XCTAssertEqual(AppAppearance.system.terminalColors(matchesApp: true, systemDark: false), AppAppearance.lightTerminal)
        XCTAssertTrue(AppAppearance.light.terminalColors(matchesApp: true, systemDark: true)?.contains("background = #ffffff\n") == true)
        let retro = AppAppearance.retro.terminalColors(matchesApp: true, systemDark: false) ?? ""
        XCTAssertTrue(retro.contains("background = #352879\n"))
        XCTAssertTrue(retro.hasSuffix("palette = 15=#ffffff\n"))
    }
}
