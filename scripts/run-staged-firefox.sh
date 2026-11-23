#!/usr/bin/env bash
set -Eeuo pipefail

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
if [[ -z "${PLAINROOT_STAGED_PREFIX:-}" ||
      -z "${DBUS_SESSION_BUS_ADDRESS:-}" ||
      -z "${XDG_RUNTIME_DIR:-}" ||
      "${XDG_DATA_HOME:-}" != "$XDG_RUNTIME_DIR"/pr.??????/data ]]; then
  exec "$ROOT_DIR/scripts/run-staged-session.sh" "$BASH" "${BASH_SOURCE[0]}" "$@"
fi

if ! firefox="$(command -v firefox)"; then
  printf 'error: Firefox is required for the staged browser\n' >&2
  exit 1
fi

host_data="${PLAINROOT_HOST_URI_XDG_DATA_HOME:-$HOME/.local/share}"
profile="${PLAINROOT_FIREFOX_DEV_PROFILE:-$host_data/plainroot/firefox-dev}"
mkdir -p -m 700 -- "$profile"
profile="$(realpath -- "$profile")"

if (( $# == 0 )); then
  set -- 'about:debugging#/runtime/this-firefox'
fi
urls=()
for url in "$@"; do
  urls+=(--url "$url")
done

# The explicit profile keeps Firefox separate from the host's default profile
# and allows subsequent launches to reuse it on the private D-Bus session.
exec "$firefox" --profile "$profile" "${urls[@]}"
