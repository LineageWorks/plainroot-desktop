#!/usr/bin/env bash
set -Eeuo pipefail

monitor_count="${LATTICE_DEBUG_MONITOR_COUNT:-1}"
if [[ ! "$monitor_count" =~ ^[1-8]$ ]]; then
  printf 'error: invalid LATTICE_DEBUG_MONITOR_COUNT: %s\n' "$monitor_count" >&2
  exit 2
fi

for ((index = 2; index <= monitor_count; ++index)); do
  name="lattice-debug-$index"
  if ! hyprctl output create headless "$name"; then
    printf 'error: failed to create debug monitor %s\n' "$name" >&2
    exit 1
  fi
  if ! hyprctl keyword monitor "$name,1920x1080@60,auto,1"; then
    printf 'error: failed to configure debug monitor %s\n' "$name" >&2
    exit 1
  fi
  printf 'Created nested headless monitor: %s (1920x1080)\n' "$name"
done

hyprctl dispatch exec wezterm
hyprctl dispatch exec "\"$LATTICE_WALLPAPERD_BIN\" --run --headless --debug --config \"$LATTICE_WALLPAPERD_CONFIG\""
