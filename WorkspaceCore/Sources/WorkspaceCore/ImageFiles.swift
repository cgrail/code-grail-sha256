import Foundation

/// The files that build the editor image. The app writes them to a temporary folder
/// and runs `container build` there.
public enum ImageFiles {
    /// Increase this number when a file below changes. The app then builds a new image.
    public static let version = 34

    public static let all: [String: String] = [
        "Containerfile": containerfile,
        "entrypoint.sh": entrypoint,
        "init-firewall.sh": firewall,
        "git-credential-token.sh": credentialHelper,
        "disable-trust.js": disableTrust,
        "allowed-hosts.txt": allowedHosts,
        "fish_prompt.fish": fishPrompt,
        "ls.fish": fishLs,
        "java.fish": javaHome,
        "install-tools.sh": installTools,
        "port-relay.js": portRelay,
        "xdg-open": xdgOpen,
        "machine-settings.js": machineSettings,
        "managed-settings.json": EditorAttention.managedSettings
    ]

    static let containerfile = #"""
    ARG BASE_IMAGE=debian:bookworm-slim

    # Node.js, npm and Yarn run on each base image. The scripts of the app and Claude Code need them.
    FROM node:22-bookworm-slim AS node

    FROM ${BASE_IMAGE}

    ARG USER_UID=501

    RUN apt-get update \
     && apt-get install -y --no-install-recommends \
        build-essential git git-lfs fish ca-certificates curl iptables ipset bind9-dnsutils dnsmasq-base iproute2 jq libstdc++6 mawk procps python3-venv less ripgrep util-linux vim wget \
     && rm -rf /var/lib/apt/lists/*

    COPY --from=node /usr/local/ /usr/local/
    COPY --from=node /opt/ /opt/

    # The Ubuntu images have a user "ubuntu" with uid 1000. The user "dev" has the host uid.
    # fish is the shell of the terminal and of the editor terminal.
    RUN if id ubuntu >/dev/null 2>&1; then userdel -r ubuntu; fi \
     && useradd --create-home --uid "${USER_UID}" --shell /usr/bin/fish dev

    RUN npm install -g @anthropic-ai/claude-code

    # The VS Code command-line tool. It downloads the matching VS Code server on first use.
    RUN arch="$(dpkg --print-architecture)" \
     && case "$arch" in arm64) os=cli-alpine-arm64 ;; amd64) os=cli-alpine-x64 ;; *) exit 1 ;; esac \
     && curl -fsSL "https://code.visualstudio.com/sha/download?build=stable&os=${os}" -o /tmp/code.tgz \
     && tar -xzf /tmp/code.tgz -C /usr/local/bin \
     && rm /tmp/code.tgz

    # Mounted folders belong to the host user. Git must accept them.
    RUN git config --system safe.directory '*' \
     && git lfs install --system

    COPY entrypoint.sh init-firewall.sh git-credential-token.sh disable-trust.js allowed-hosts.txt port-relay.js machine-settings.js /usr/local/share/code-grail/
    RUN chmod 755 /usr/local/share/code-grail/*.sh

    # Programs that open a web page, like a dev server, ask the app on the Mac to open it.
    COPY xdg-open /usr/local/bin/
    RUN chmod 755 /usr/local/bin/xdg-open

    # A short prompt: the container shows only one worktree, so the full path tells nothing.
    # ls shows one entry per line, with readable sizes and a mark for folders.
    COPY fish_prompt.fish ls.fish /etc/fish/functions/

    # Hooks of Claude Code that tell the app when Claude in VS Code waits for the user.
    COPY managed-settings.json /etc/claude-code/

    # Pushes use the git token from the app settings.
    RUN git config --system credential.helper /usr/local/share/code-grail/git-credential-token.sh

    # The tools of the project come last, so that images with other tools share the layers above.
    COPY java.fish /etc/fish/conf.d/
    COPY install-tools.sh /usr/local/share/code-grail/
    ENV PATH=/opt/tools/bin:$PATH
    ARG TOOLS=""
    RUN bash /usr/local/share/code-grail/install-tools.sh ${TOOLS}

    EXPOSE 8000
    ENTRYPOINT ["/usr/local/share/code-grail/entrypoint.sh"]
    """#

    /// Runs as root: prepares the folders, sets the firewall, then starts the editor as `dev`
    /// with no capabilities left.
    static let entrypoint = #"""
    #!/bin/bash
    set -euo pipefail

    for dir in /home/dev /data/server /data/cli /data/extensions /data/claude; do
      mkdir -p "$dir"
      if ! chown dev:dev "$dir" 2>/dev/null; then
        # A folder of the Mac: root cannot change its owner, but the Mac lets dev write to it.
        setpriv --reuid=dev --regid=dev --init-groups test -w "$dir" \
          || { echo "ERROR: The user dev cannot write to $dir." >&2; exit 71; }
      fi
    done

    # serve-web has no --extensions-dir: the server keeps extensions in <server-data-dir>/extensions.
    # As dev, because root has no CAP_DAC_OVERRIDE to write into a folder dev owns.
    [ -e /data/server/extensions ] || setpriv --reuid=dev --regid=dev --init-groups ln -s /data/extensions /data/server/extensions

    # The Claude Code settings, skills and plugins of the Mac. The mounts are read-only,
    # so the container cannot change them on the Mac.
    setpriv --reuid=dev --regid=dev --init-groups sh -c '
      if [ -f /data/host-claude/settings.json ]; then
        cp /data/host-claude/settings.json /data/claude/settings.json
      fi
      for name in skills plugins; do
        link="/data/claude/$name"
        if [ -n "$0" ] && [ -d "$0/$name" ]; then
          # Keep the folder that the container had before.
          if [ -e "$link" ] && [ ! -L "$link" ]; then mv "$link" "$link.container"; fi
          ln -sfn "$0/$name" "$link"
        elif [ -L "$link" ]; then
          rm "$link"
        fi
      done
    ' "${WW_HOST_CLAUDE:-}"

    if [ "${WW_FIREWALL:-on}" = "on" ]; then
      if ! /usr/local/share/code-grail/init-firewall.sh; then
        echo "ERROR: The firewall setup failed. The editor does not start without it." >&2
        echo "Turn off the firewall in the app settings if this container runtime cannot run iptables." >&2
        exit 70
      fi
      # The kernel writes the log lines of the firewall. This copies them to the container output for the app.
      dmesg --follow --time-format iso 2>/dev/null | grep --line-buffered "ww-net " &
      # A local DNS cache logs the host name of each address, so that the log names blocked addresses too.
      # The root file system is read-only, so NAT sends the DNS queries to the cache, except its own.
      servers="$(awk '/^nameserver/ {print "--server=" $2}' /etc/resolv.conf)"
      dnsmasq --keep-in-foreground --no-resolv $servers --no-hosts --addn-hosts=/run/allowed-hosts --listen-address=127.0.0.1 --port=5353 --bind-interfaces \
        --user=nobody --log-queries=extra --log-facility=- 2>&1 \
        | mawk -W interactive '$4 ~ /^query\[/ { name[$2] = $5 }
               ($4 == "reply" || $4 == "cached") && $6 == "is" && $7 ~ /^[0-9.]+$/ && ($2 in name) { print "ww-net host " $7 " " name[$2] }' &
      # Only a working cache gets the queries, so that DNS keeps working without it.
      for _ in 1 2 3 4 5 6 7 8 9 10; do
        if dig @127.0.0.1 -p 5353 +short +time=1 +tries=1 localhost >/dev/null 2>&1; then
          # After the redirect, the filter sees port 5353, so it must accept that port too.
          for proto in udp tcp; do
            { iptables -I OUTPUT -p "$proto" -d 127.0.0.1 --dport 5353 -j ACCEPT \
                && iptables -t nat -A OUTPUT -p "$proto" --dport 53 -m owner ! --uid-owner nobody -j REDIRECT --to-ports 5353; } \
              || echo "WARNING: the network log shows no host names for blocked addresses." >&2
          done
          break
        fi
        sleep 0.2
      done
    fi

    # The scripts of the app use the Node.js of the image, not the version of the project.
    # Forwarded ports: a relay as dev finds the servers, and makes the servers on localhost reachable from the Mac.
    setpriv --reuid=dev --regid=dev --init-groups --inh-caps=-all --bounding-set=-all --no-new-privs \
      /usr/local/bin/node /usr/local/share/code-grail/port-relay.js &

    # The VS Code settings of the app, like the assistant and Retro. They come after the user settings in the browser.
    setpriv --reuid=dev --regid=dev --init-groups /usr/local/bin/node /usr/local/share/code-grail/machine-settings.js "${WW_EDITOR_SETTINGS:-null}" \
      || echo "WARNING: The VS Code settings from the app do not apply." >&2

    if [ -d /opt/tools/java ]; then export JAVA_HOME=/opt/tools/java; fi

    token="${WW_TOKEN:?WW_TOKEN is not set}"
    unset WW_TOKEN

    exec setpriv --reuid=dev --regid=dev --init-groups --inh-caps=-all --bounding-set=-all --no-new-privs \
      env HOME=/home/dev \
          VSCODE_CLI_DATA_DIR=/data/cli \
          CLAUDE_CONFIG_DIR=/data/claude \
          DISABLE_AUTOUPDATER=1 \
          "NODE_OPTIONS=--require /usr/local/share/code-grail/disable-trust.js" \
      code serve-web \
        --host 0.0.0.0 \
        --port 8000 \
        --connection-token "$token" \
        --accept-server-license-terms \
        --server-base-path "${WW_BASE_PATH:-/}" \
        --server-data-dir /data/server
    """#

    /// The container is the sandbox, so the editor trusts every folder: no restricted mode.
    /// `code serve-web` cannot give `--disable-workspace-trust` to the server it starts, so this
    /// Node preload adds it. Other Node processes get `NODE_OPTIONS` too, and the preload does nothing there.
    static let disableTrust = #"""
    if (/\/out\/server-main\.js$/.test(process.argv[1] || "")) process.argv.push("--disable-workspace-trust");
    """#

    /// Default deny for outgoing traffic. Based on the reference devcontainer of Claude Code.
    static let firewall = #"""
    #!/bin/bash
    set -euo pipefail

    iptables -F
    iptables -X
    ipset destroy allowed-hosts 2>/dev/null || true

    # DNS and loopback.
    iptables -A OUTPUT -p udp --dport 53 -j ACCEPT
    iptables -A OUTPUT -p tcp --dport 53 -j ACCEPT
    iptables -A INPUT -p udp --sport 53 -j ACCEPT
    iptables -A INPUT -p tcp --sport 53 -j ACCEPT
    iptables -A INPUT -i lo -j ACCEPT
    iptables -A OUTPUT -o lo -j ACCEPT

    ipset create allowed-hosts hash:net

    # The DNS cache answers with the addresses in this file. Hosts like the extension store change
    # their addresses often, and the firewall allows only the ones it finds here.
    # shortcut: the addresses stay until the next start, look them up again if a host drops old ones sooner.
    hosts_file=/run/allowed-hosts
    : > "$hosts_file"
    chmod 644 "$hosts_file"

    add_host() {
      local host="$1"
      local ips
      # The app allows an address without a host name as the address itself.
      if [[ "$host" =~ ^[0-9]+(\.[0-9]+){3}$ ]]; then
        ips="$host"
      else
        ips="$(dig +short A "$host" | grep -E '^[0-9]+(\.[0-9]+){3}$' || true)"
      fi
      if [ -z "$ips" ]; then
        echo "WARNING: no address for $host" >&2
        return
      fi
      for ip in $ips; do
        ipset add -exist allowed-hosts "$ip"
        [ "$ip" = "$host" ] || echo "$ip $host" >> "$hosts_file"
        # The network log of the app shows the host name for this address.
        echo "ww-net host $ip $host"
      done
    }

    while read -r host || [ -n "$host" ]; do
      case "$host" in ''|'#'*) continue ;; esac
      add_host "$host"
    done < /usr/local/share/code-grail/allowed-hosts.txt

    IFS=',' read -r -a extra <<< "${WW_EXTRA_HOSTS:-}"
    for host in "${extra[@]}"; do
      [ -n "$host" ] && add_host "$host"
    done

    # The app on the host connects to the editor port.
    iptables -A INPUT -p tcp --dport 8000 -j ACCEPT
    # The forwarded ports: the Mac connects from the address of the gateway. Other containers stay out.
    gateway="$(ip route | awk '/^default/ {print $3; exit}')"
    [ -n "$gateway" ] && iptables -A INPUT -p tcp -s "$gateway" -j ACCEPT
    iptables -A INPUT -m state --state ESTABLISHED,RELATED -j ACCEPT
    iptables -A OUTPUT -m state --state ESTABLISHED,RELATED -j ACCEPT
    # The network log of the app: each new outgoing connection, allowed or blocked.
    iptables -A OUTPUT -m state --state NEW -m set --match-set allowed-hosts dst -j LOG --log-prefix "ww-net allow "
    iptables -A OUTPUT -m set --match-set allowed-hosts dst -j ACCEPT

    iptables -P INPUT DROP
    iptables -P FORWARD DROP
    iptables -P OUTPUT DROP
    iptables -A OUTPUT -m state --state NEW -j LOG --log-prefix "ww-net block "
    iptables -A OUTPUT -j REJECT --reject-with icmp-admin-prohibited

    if curl --connect-timeout 5 -s https://example.com >/dev/null 2>&1; then
      echo "ERROR: example.com is reachable. The firewall does not work." >&2
      exit 1
    fi
    echo "Firewall is active."
    """#

    /// Hosts that every container can reach when the firewall is on.
    static let allowedHosts = """
    # Claude Code: API and sign-in with a Claude account
    api.anthropic.com
    claude.ai
    console.anthropic.com
    platform.claude.com
    statsig.anthropic.com
    sentry.io
    # VS Code server download and extensions
    update.code.visualstudio.com
    vscode.download.prss.microsoft.com
    marketplace.visualstudio.com
    vscode.blob.core.windows.net
    anthropic.gallerycdn.vsassets.io
    anthropic.gallery.vsassets.io
    main.vscode-cdn.net
    """
}
