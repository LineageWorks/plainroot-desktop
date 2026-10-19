#!/usr/bin/env bash
set -Eeuo pipefail

monitor_count="${PLAINROOT_DEBUG_MONITOR_COUNT:-1}"
phone_size="${PLAINROOT_DEBUG_PHONE_SIZE:-}"
if [[ ! "$monitor_count" =~ ^[1-8]$ ]]; then
  printf 'error: invalid PLAINROOT_DEBUG_MONITOR_COUNT: %s\n' "$monitor_count" >&2
  exit 2
fi

for ((index = 2; index <= monitor_count; ++index)); do
  name="plainroot-debug-$index"
  size="1920x1080"
  if ((index == 2)) && [[ -n "$phone_size" ]]; then
    size="$phone_size"
  fi
  if ! hyprctl output create headless "$name"; then
    printf 'error: failed to create debug monitor %s\n' "$name" >&2
    exit 1
  fi
  if ! hyprctl keyword monitor "$name,$size@60,auto,1"; then
    printf 'error: failed to configure debug monitor %s\n' "$name" >&2
    exit 1
  fi
  printf 'Created nested headless monitor: %s (%s)\n' "$name" "$size"
done

if [[ -n "$phone_size" ]]; then
  if ! hyprctl dispatch focusmonitor plainroot-debug-2; then
    printf 'error: failed to focus phone-sized monitor plainroot-debug-2\n' >&2
    exit 1
  fi
fi

hyprctl dispatch exec wezterm
hyprctl dispatch exec "\"$PLAINROOT_WALLPAPERD_BIN\" --run --headless --debug --config \"$PLAINROOT_WALLPAPERD_CONFIG\""
