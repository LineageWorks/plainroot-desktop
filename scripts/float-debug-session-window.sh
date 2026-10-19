#!/usr/bin/env bash
set -Eeuo pipefail

if (($# != 6)); then
  printf 'Usage: %s PID WIDTH HEIGHT HOST_RUNTIME_DIR HOST_INSTANCE HYPRCTL\n' "${0##*/}" >&2
  exit 2
fi

nested_pid="$1"
width="$2"
height="$3"
host_runtime_dir="$4"
host_instance="$5"
hyprctl_bin="$6"

if [[ ! "$nested_pid" =~ ^[0-9]+$ || ! "$width" =~ ^[0-9]+$ || ! "$height" =~ ^[0-9]+$ ]]; then
  printf 'error: invalid nested window process or dimensions\n' >&2
  exit 2
fi

host_hyprctl() {
  env \
    XDG_RUNTIME_DIR="$host_runtime_dir" \
    HYPRLAND_INSTANCE_SIGNATURE="$host_instance" \
    "$hyprctl_bin" "$@"
}

window_address=""
for _ in {1..100}; do
  clients_json="$(host_hyprctl -j clients 2>/dev/null || true)"
  window_address="$(python3 -c '
import json
import sys

try:
    clients = json.load(sys.stdin)
except (json.JSONDecodeError, ValueError):
    sys.exit(0)

pid = int(sys.argv[1])
# Aquamarine sets the app ID for its nested Wayland output to "aquamarine".
for client in clients:
    if client.get("pid") == pid and client.get("class") == "aquamarine":
        print(client.get("address", ""))
        break
' "$nested_pid" <<<"$clients_json" 2>/dev/null || true)"
  if [[ -n "$window_address" ]]; then
    break
  fi
  if ! kill -0 "$nested_pid" 2>/dev/null; then
    printf 'error: nested Hyprland exited before its host window appeared\n' >&2
    exit 1
  fi
  sleep 0.1
done

if [[ -z "$window_address" ]]; then
  printf 'error: timed out waiting for nested Hyprland host window\n' >&2
  exit 1
fi

host_hyprctl dispatch focuswindow "address:$window_address" >/dev/null
host_hyprctl dispatch setfloating "address:$window_address" >/dev/null
host_hyprctl dispatch resizewindowpixel \
  "exact $width $height,address:$window_address" >/dev/null
host_hyprctl dispatch centerwindow >/dev/null

printf 'Floated nested Hyprland window at %sx%s\n' "$width" "$height"
