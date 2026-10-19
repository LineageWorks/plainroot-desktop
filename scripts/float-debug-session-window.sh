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
if ! clients_json="$(host_hyprctl -j clients 2>&1)"; then
  printf 'error: cannot query host Hyprland instance %s: %s\n' \
    "$host_instance" "${clients_json:-IPC query failed}" >&2
  exit 1
fi

for _ in {1..300}; do
  if ! clients_json="$(host_hyprctl -j clients 2>&1)"; then
    printf 'error: host Hyprland IPC stopped responding while waiting for the nested window: %s\n' \
      "${clients_json:-IPC query failed}" >&2
    exit 1
  fi
  window_address="$(python3 -c '
import json
import sys

try:
    clients = json.load(sys.stdin)
except (json.JSONDecodeError, ValueError):
    sys.exit(0)

pid = int(sys.argv[1])
for client in clients:
    # The nested compositor PID uniquely identifies its Wayland toplevel. Do not
    # depend on the host compositor's interpretation of its app ID/class.
    if client.get("pid") == pid:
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
  printf 'error: timed out after 30 seconds waiting for nested Hyprland host window (PID %s)\n' \
    "$nested_pid" >&2
  exit 1
fi

dispatch_or_fail() {
  local description="$1"
  shift
  local output
  if ! output="$(host_hyprctl dispatch "$@" 2>&1)"; then
    printf 'error: host Hyprland failed to %s nested window %s: %s\n' \
      "$description" "$window_address" "${output:-dispatch failed}" >&2
    exit 1
  fi
}

dispatch_or_fail 'focus' focuswindow "address:$window_address"
dispatch_or_fail 'float' setfloating "address:$window_address"
dispatch_or_fail 'resize' resizewindowpixel \
  "exact $width $height,address:$window_address"
dispatch_or_fail 'center' centerwindow

printf 'Floated nested Hyprland window at %sx%s\n' "$width" "$height"
