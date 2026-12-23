import Foundation

extension ImageFiles {
    /// Git asks this helper for a password. It gives the token from the app only over HTTPS
    /// and only to the git host of the app, github.com.
    static let credentialHelper = #"""
    #!/bin/bash
    [ "${1:-}" = "get" ] || exit 0

    protocol=""
    host=""
    while IFS='=' read -r key value; do
      [ -z "$key" ] && break
      case "$key" in
        protocol) protocol="$value" ;;
        host) host="$value" ;;
      esac
    done

    if [ "$protocol" = "https" ] && [ -n "${WW_GIT_HOST:-}" ] && [ "$host" = "$WW_GIT_HOST" ] \
       && [ -n "${WW_GIT_TOKEN:-}" ]; then
      echo "username=x-access-token"
      echo "password=$WW_GIT_TOKEN"
    fi
    """#
}
