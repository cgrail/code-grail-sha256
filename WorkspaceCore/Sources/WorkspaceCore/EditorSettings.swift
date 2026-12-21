import Foundation

/// The machine settings of VS Code that come from the app: the same for a container, a VM and a folder on the Mac.
/// The machine settings come after the user settings in the browser.
public enum EditorSettings {
    /// The settings of the app. `NSNull` removes a setting again, for example the retro colors after **Retro**.
    /// - Parameter aiFeatures: `false` turns off the chat and the AI features of VS Code.
    public static func values(aiFeatures: Bool, appearance: AppAppearance) -> [String: Any] {
        let retro = appearance == .retro
        return [
            "chat.disableAIFeatures": aiFeatures ? NSNull() : true,
            // VS Code follows the light or dark look of the web view, also when it changes.
            "window.autoDetectColorScheme": !retro,
            "workbench.colorTheme": retro ? "Default Dark Modern" : NSNull(),
            "workbench.colorCustomizations": retro ? retroColors : NSNull(),
        ]
    }

    /// `values` as JSON, for the container: `machine-settings.js` puts them into the file.
    public static func json(_ values: [String: Any]) -> String {
        String(decoding: (try? JSONSerialization.data(withJSONObject: values, options: .sortedKeys)) ?? Data("{}".utf8),
               as: UTF8.self)
    }

    /// The machine settings from `old`, the JSON of the file, with `values`. `nil` when `old` is not plain JSON:
    /// the file then stays as it is. Like `machine-settings.js` in the container.
    public static func merged(old: Data?, values: [String: Any]) -> Data? {
        var settings: [String: Any] = [:]
        if let old {
            guard let parsed = try? JSONSerialization.jsonObject(with: old) as? [String: Any] else { return nil }
            settings = parsed
        }
        for (key, value) in values {
            settings[key] = value is NSNull ? nil : value
        }
        return try? JSONSerialization.data(withJSONObject: settings, options: [.prettyPrinted, .sortedKeys])
    }

    static let retroColors: [String: String] = {
        let blue = "#" + Retro.blue, light = "#" + Retro.lightBlue, text = "#" + Retro.text, deep = "#" + Retro.deepBlue
        return [
            "foreground": text, "focusBorder": light, "contrastBorder": light,
            "editor.background": blue, "editor.foreground": text, "editorCursor.foreground": text,
            "editor.selectionBackground": light, "editor.lineHighlightBackground": deep,
            "editorLineNumber.foreground": light, "editorLineNumber.activeForeground": text,
            "editorGutter.background": blue, "editorWidget.background": deep,
            "activityBar.background": light, "activityBar.foreground": "#ffffff", "activityBar.inactiveForeground": blue,
            "activityBarBadge.background": blue, "activityBarBadge.foreground": text,
            "sideBar.background": deep, "sideBar.foreground": text, "sideBarSectionHeader.background": blue,
            "titleBar.activeBackground": light, "titleBar.activeForeground": "#ffffff",
            "titleBar.inactiveBackground": light, "titleBar.inactiveForeground": blue,
            "statusBar.background": light, "statusBar.foreground": "#ffffff", "statusBar.noFolderBackground": light,
            "editorGroupHeader.tabsBackground": deep, "tab.activeBackground": blue, "tab.activeForeground": text,
            "tab.inactiveBackground": deep, "tab.inactiveForeground": light, "tab.border": deep,
            "panel.background": blue, "panel.border": light, "terminal.background": blue, "terminal.foreground": text,
            "input.background": deep, "input.foreground": text, "dropdown.background": deep,
            "button.background": light, "button.foreground": "#ffffff", "badge.background": light,
            "list.activeSelectionBackground": light, "list.activeSelectionForeground": "#ffffff",
            "list.inactiveSelectionBackground": deep, "list.hoverBackground": deep,
            "quickInput.background": deep, "menu.background": deep, "menu.foreground": text,
        ]
    }()
}

extension AppSettings {
    /// The machine settings of VS Code from these settings.
    public var editorSettings: [String: Any] {
        EditorSettings.values(aiFeatures: editorAssistant == .copilot, appearance: appearance)
    }
}
