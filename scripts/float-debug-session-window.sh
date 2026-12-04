#!/usr/bin/env bash
set -Eeuo pipefail

if (($# < 6 || $# > 7)); then
  printf 'Usage: %s PID WIDTH HEIGHT HOST_RUNTIME_DIR HOST_INSTANCE HYPRCTL [SPECIAL_WORKSPACE]\n' "${0##*/}" >&2
  exit 2
fi

nested_pid="$1"
width="$2"
height="$3"
host_runtime_dir="$4"
host_instance="$5"
hyprctl_bin="$6"
special_workspace="${7:-}"

if [[ ! "$nested_pid" =~ ^[0-9]+$ ]] ||
   { [[ -n "$width" || -n "$height" ]] &&
     [[ ! "$width" =~ ^[0-9]+$ || ! "$height" =~ ^[0-9]+$ ]]; }; then
  printf 'error: invalid nested window process or dimensions\n' >&2
  exit 2
fi

if [[ -n "$special_workspace" &&
      ! "$special_workspace" =~ ^[A-Za-z0-9][A-Za-z0-9_.-]*$ ]]; then
  printf 'error: invalid special workspace name\n' >&2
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
    # Match the compositor PID without relying on the reported app ID or class.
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

if [[ ! "$window_address" =~ ^0x[[:xdigit:]]+$ ]]; then
  printf 'error: host Hyprland returned an invalid address for the nested window: %s\n' \
    "$window_address" >&2
  exit 1
fi

# Hyprland 0.56 uses Lua dispatcher objects. Resolve the address to a window
# object, then pass that object to each dispatcher instead of using the removed
# legacy `dispatch <name> address:...` syntax.
placement=""
if [[ -n "$special_workspace" ]]; then
  placement="
    local name = '$special_workspace'
    local target_workspace = 'special:' .. name
    if not window.workspace or window.workspace.name ~= target_workspace then
      hl.dispatch(hl.dsp.window.move({ window = window, workspace = target_workspace, follow = false }))
    end
    if not window.workspace or window.workspace.name ~= target_workspace then
      error('nested Hyprland window did not move into ' .. target_workspace)
    end
    if not window.workspace.visible then
      hl.dispatch(hl.dsp.workspace.toggle_special(name))
    end
    if not window.workspace.visible then
      error('could not show ' .. target_workspace)
    end"
fi
if [[ -n "$width" ]]; then
  placement+="
    hl.dispatch(hl.dsp.window.float({ action = 'enable', window = window }))
    hl.dispatch(hl.dsp.window.resize({ x = $width, y = $height, window = window }))
    hl.dispatch(hl.dsp.window.center({ window = window }))"
fi
lua_program="local target = '$window_address'
for _, window in pairs(hl.get_windows()) do
  if window.address == target then
$placement
    hl.dispatch(hl.dsp.focus({ window = window }))
    return
  end
end
error('nested Hyprland window not found: ' .. target)"

if ! output="$(host_hyprctl eval "$lua_program" 2>&1)" || [[ "$output" != ok ]]; then
  printf 'error: host Hyprland failed to place nested window %s: %s\n' \
    "$window_address" "${output:-Lua evaluation failed}" >&2
  exit 1
fi

if [[ -n "$special_workspace" ]]; then
  printf 'Opened nested Hyprland window in special:%s\n' "$special_workspace"
fi
if [[ -n "$width" ]]; then
  printf 'Floated nested Hyprland window at %sx%s\n' "$width" "$height"
fi
