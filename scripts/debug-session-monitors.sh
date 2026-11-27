#!/usr/bin/env bash
set -Eeuo pipefail

session_log="${PLAINROOT_DEBUG_SESSION_LOG:-/dev/null}"
log() {
  printf '%s\n' "$*" >> "$session_log"
}

monitor_count="${PLAINROOT_DEBUG_MONITOR_COUNT:-1}"
if [[ ! "$monitor_count" =~ ^[1-8]$ ]]; then
  printf 'error: invalid PLAINROOT_DEBUG_MONITOR_COUNT: %s\n' "$monitor_count" >&2
  exit 2
fi
for ((index = 2; index <= monitor_count; ++index)); do
  name="plainroot-debug-$index"
  size="1920x1080"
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

wayland_display=""
for _ in {1..50}; do
  for socket in "$XDG_RUNTIME_DIR"/wayland-*; do
    if [[ -S "$socket" ]]; then
      wayland_display="${socket##*/}"
      break 2
    fi
  done
  sleep 0.1
done
if [[ -z "$wayland_display" ]]; then
  log "error: no nested Wayland socket found in $XDG_RUNTIME_DIR"
  printf 'error: no nested Wayland socket found in %s\n' "$XDG_RUNTIME_DIR" >&2
  exit 1
fi

log "Nested Wayland display: $wayland_display"
# The supervisor starts clients only after the compositor has configured outputs.
ready_file="$XDG_RUNTIME_DIR/debug-monitors.ready"
printf '%s\n%s\n' "$wayland_display" "${HYPRLAND_INSTANCE_SIGNATURE:?}" > "$ready_file.pending"
mv -T -- "$ready_file.pending" "$ready_file"
