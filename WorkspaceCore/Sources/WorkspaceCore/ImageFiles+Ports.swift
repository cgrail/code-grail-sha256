import Foundation

/// The files of the forwarded ports: the relay that finds the servers, and `xdg-open`.
extension ImageFiles {
    /// Runs as `dev`. Each second, it writes the ports of the servers of the user to `/tmp/code-grail-ports`, which
    /// the app reads. VS Code and its extensions in `/data` stay out, and so does the editor port 8000.
    /// A server that listens only on localhost gets a relay on the address of the container, so that the Mac reaches it.
    static let portRelay = #"""
    const fs = require("fs");
    const net = require("net");
    const os = require("os");

    const portsFile = "/tmp/code-grail-ports";
    const editorPort = 8000;
    const relays = new Map();

    function safe(read, fallback) {
      try { return read(); } catch { return fallback; }
    }

    // The command of the process of each socket, by inode. Only the processes of dev are readable.
    function socketOwners() {
      const owners = new Map();
      for (const pid of safe(() => fs.readdirSync("/proc"), [])) {
        if (!/^\d+$/.test(pid)) continue;
        const command = safe(() => fs.readFileSync(`/proc/${pid}/cmdline`, "utf8").split("\0")[0], "");
        for (const fd of safe(() => fs.readdirSync(`/proc/${pid}/fd`), [])) {
          const link = safe(() => fs.readlinkSync(`/proc/${pid}/fd/${fd}`), "");
          if (link.startsWith("socket:[")) owners.set(link.slice(8, -1), { pid: Number(pid), command });
        }
      }
      return owners;
    }

    // 127.0.0.1 and the other addresses 127.x, ::1, and ::ffff:127.x.
    function isLocalhost(hex) {
      if (hex.length === 8) return hex.endsWith("7F");
      return hex === "00000000000000000000000001000000" || (hex.startsWith("0000000000000000FFFF0000") && hex.endsWith("7F"));
    }

    // The listening ports of the servers of the user. The value is true when the server listens only on localhost.
    function servers() {
      const owners = socketOwners();
      const ports = new Map();
      for (const file of ["/proc/net/tcp", "/proc/net/tcp6"]) {
        for (const line of safe(() => fs.readFileSync(file, "utf8"), "").split("\n").slice(1)) {
          const fields = line.trim().split(/\s+/);
          if (fields.length < 10 || fields[3] !== "0A") continue;
          const owner = owners.get(fields[9]);
          if (!owner || owner.pid === process.pid || owner.command.startsWith("/data/")) continue;
          const [address, hex] = fields[1].split(":");
          const port = parseInt(hex, 16);
          if (port === editorPort) continue;
          ports.set(port, (ports.get(port) ?? true) && isLocalhost(address));
        }
      }
      return ports;
    }

    function containerAddress() {
      for (const entries of Object.values(os.networkInterfaces())) {
        for (const entry of entries || []) {
          if (entry.family === "IPv4" && !entry.internal) return entry.address;
        }
      }
      return null;
    }

    function relay(port, host) {
      const server = net.createServer((client) => {
        const target = net.connect({ port, host: "localhost", autoSelectFamily: true });
        client.pipe(target).pipe(client);
        target.on("error", () => client.destroy());
        client.on("error", () => target.destroy());
      });
      // Another program listens on this address already.
      server.on("error", () => {});
      server.listen(port, host);
      return server;
    }

    function update() {
      const found = servers();
      const host = containerAddress();
      for (const [port, onlyLocalhost] of found) {
        if (onlyLocalhost && host && !relays.has(port)) relays.set(port, relay(port, host));
      }
      for (const [port, server] of relays) {
        if (!found.get(port)) {
          server.close();
          relays.delete(port);
        }
      }
      const text = [...found.keys()].sort((a, b) => a - b).join("\n") + "\n";
      fs.writeFileSync(portsFile + ".new", text);
      fs.renameSync(portsFile + ".new", portsFile);
    }

    setInterval(() => safe(update, null), 1000);
    safe(update, null);
    """#

    /// Programs like a dev server call `xdg-open` to show a page. The app on the Mac reads the address
    /// from `/tmp/code-grail-open` and opens it, but only the address of a server in this container.
    static let xdgOpen = #"""
    #!/bin/sh
    [ -n "${1:-}" ] && printf '%s\n' "$1" >> /tmp/code-grail-open
    exit 0
    """#
}
