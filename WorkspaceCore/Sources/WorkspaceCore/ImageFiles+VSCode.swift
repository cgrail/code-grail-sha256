import Foundation

extension ImageFiles {
    /// Sets the machine settings of the VS Code server that come from the app, and keeps the others.
    /// `off` turns off the chat and the AI features of VS Code, `on` removes that setting again.
    /// A file that is not plain JSON stays as it is.
    static let machineSettings = #"""
    const fs = require("fs");
    const dir = "/data/server/data/Machine";
    const file = dir + "/settings.json";
    let settings = {};
    try {
      settings = JSON.parse(fs.readFileSync(file, "utf8"));
    } catch (error) {
      if (error.code !== "ENOENT") {
        console.error("WARNING: " + file + " is not plain JSON. The assistant from the app settings does not apply.");
        process.exit(0);
      }
    }
    if (process.argv[2] === "off") {
      settings["chat.disableAIFeatures"] = true;
    } else {
      delete settings["chat.disableAIFeatures"];
    }
    fs.mkdirSync(dir, { recursive: true });
    fs.writeFileSync(file, JSON.stringify(settings, null, 2) + "\n");
    """#

    /// The container is the sandbox, so the editor trusts every folder: no restricted mode.
    /// `code serve-web` cannot give `--disable-workspace-trust` to the server it starts, so this
    /// Node preload adds it. Other Node processes get `NODE_OPTIONS` too, and the preload does nothing there.
    static let disableTrust = #"""
    if (/\/out\/server-main\.js$/.test(process.argv[1] || "")) process.argv.push("--disable-workspace-trust");
    """#

    /// A Node preload, in the container and on the Mac: the VS Code server installs `code-grail-keys.vsix`
    /// from the folder of the preload when it starts. The processes that the server starts do not get the preload.
    public static let installKeys = #"""
    if (/\/out\/server-main\.js$/.test(process.argv[1] || "")) {
      process.argv.push("--start-server", "--install-extension", require("path").join(__dirname, "code-grail-keys.vsix"));
      delete process.env.NODE_OPTIONS;
    }
    """#

    /// The key that opens the last Claude Code tab, like **Claude Code: Open** in VS Code. The app sends it.
    public static let claudeKey = (vsCode: "ctrl+alt+shift+f19", keyCode: UInt16(0x50))

    /// The `package.json` of the extension with the keys of the app. It has no code.
    public static let keysExtension = """
    {
      "name": "keys",
      "publisher": "code-grail",
      "displayName": "Code Grail Keys",
      "description": "The keys that Code Grail sends to VS Code.",
      "version": "1.0.0",
      "engines": { "vscode": "^1.80.0" },
      "contributes": {
        "keybindings": [{ "command": "claude-vscode.editor.openLast", "key": "\(claudeKey.vsCode)" }]
      }
    }
    """
}
