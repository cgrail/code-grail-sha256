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
}
