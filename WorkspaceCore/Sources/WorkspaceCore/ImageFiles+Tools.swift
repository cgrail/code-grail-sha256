/// The tools of a project in the image, like a version of Node.js or Java.
extension ImageFiles {
    /// Installs tools like `node@20` with mise during the build of the image, where the firewall does not apply.
    /// `make` comes with a C and C++ compiler from the packages of the Linux system,
    /// and with the tools that the Linux kernel needs.
    /// The links in `/opt/tools/bin` come first in the `PATH`. mise itself does not stay: it would read files of the project.
    static let installTools = #"""
    #!/bin/bash
    set -euo pipefail

    mkdir -p /opt/tools/bin
    [ "$#" -gt 0 ] || exit 0

    export MISE_DATA_DIR=/opt/mise MISE_CACHE_DIR=/tmp/mise-cache MISE_YES=1
    curl -fsSL https://mise.run | MISE_INSTALL_PATH=/tmp/mise sh
    for tool in "$@"; do
      if [ "$tool" = make ]; then
        apt-get update
        apt-get install -y --no-install-recommends build-essential flex bison bc libssl-dev libelf-dev
        rm -rf /var/lib/apt/lists/*
        continue
      fi
      if ! /tmp/mise install "$tool"; then
        echo "ERROR: The image cannot install $tool. Select another version in Tools of the Sandbox card." >&2
        exit 1
      fi
      /tmp/mise bin-paths "$tool" | while read -r dir; do ln -sf "$dir"/* /opt/tools/bin/; done
      case "$tool" in java@*) ln -sfn "$(/tmp/mise where "$tool")" /opt/tools/java ;; esac
    done
    rm -rf /tmp/mise /tmp/mise-cache
    """#

    /// The shells of the terminal start without the entrypoint.
    static let javaHome = #"""
    if test -d /opt/tools/java
        set -gx JAVA_HOME /opt/tools/java
    end
    """#
}
