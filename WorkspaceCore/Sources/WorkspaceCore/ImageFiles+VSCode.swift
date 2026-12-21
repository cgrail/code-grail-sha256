import Foundation

extension ImageFiles {
    /// Sets the machine settings of the VS Code server that come from the app (`EditorSettings`), and keeps the others.
    /// The argument is a JSON object. A `null` value removes the setting. A file that is not plain JSON stays as it is.
    static let machineSettings = #"""
    const fs = require("fs");
    const dir = "/data/server/data/Machine";
    const file = dir + "/settings.json";
    let settings = {};
    try {
      settings = JSON.parse(fs.readFileSync(file, "utf8"));
    } catch (error) {
      if (error.code !== "ENOENT") {
        console.error("WARNING: " + file + " is not plain JSON. The VS Code settings from the app do not apply.");
        process.exit(0);
      }
    }
    const values = JSON.parse(process.argv[2] || "null") || {};
    for (const [key, value] of Object.entries(values)) {
      if (value === null) {
        delete settings[key];
      } else {
        settings[key] = value;
      }
    }
    fs.mkdirSync(dir, { recursive: true });
    fs.writeFileSync(file, JSON.stringify(settings, null, 2) + "\n");
    """#
}
