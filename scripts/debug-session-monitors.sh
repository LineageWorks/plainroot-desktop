#!/usr/bin/env bash
set -Eeuo pipefail

session_log="${PLAINROOT_DEBUG_SESSION_LOG:-/dev/null}"
log() {
  printf '%s\n' "$*" >> "$session_log"
}

monitor_count="${PLAINROOT_DEBUG_MONITOR_COUNT:-1}"
skip_wallpaperd="${PLAINROOT_DEBUG_SKIP_WALLPAPERD:-0}"
if [[ ! "$monitor_count" =~ ^[1-8]$ ]]; then
  printf 'error: invalid PLAINROOT_DEBUG_MONITOR_COUNT: %s\n' "$monitor_count" >&2
  exit 2
fi
if [[ "$skip_wallpaperd" != 0 && "$skip_wallpaperd" != 1 ]]; then
  printf 'error: invalid PLAINROOT_DEBUG_SKIP_WALLPAPERD: %s\n' \
    "$skip_wallpaperd" >&2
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
lua_quote() {
  local value="$1"
  value="${value//\\/\\\\}"
  value="${value//\"/\\\"}"
  value="${value//$'\n'/\\n}"
  value="${value//$'\r'/\\r}"
  value="${value//$'\t'/\\t}"
  value="${value//$'\b'/\\b}"
  value="${value//$'\f'/\\f}"
  value="${value//$'\v'/\\v}"
  value="${value//$'\a'/\\a}"
  printf '"%s"' "$value"
}

launch_client() {
  local label="$1"
  shift
  local command
  local -a launch_environment=("WAYLAND_DISPLAY=$wayland_display")
  if [[ -n "${PLAINROOT_DEBUG_PIPEWIRE_RUNTIME_DIR:-}" ]]; then
    launch_environment+=(
      "PIPEWIRE_RUNTIME_DIR=$PLAINROOT_DEBUG_PIPEWIRE_RUNTIME_DIR"
    )
  fi
  printf -v command '%q ' env "${launch_environment[@]}" "$@"
  command="${command% }"
  log "Launching $label: $command"
  local lua_command
  printf -v lua_command 'hl.dispatch(hl.dsp.exec_cmd(%s))' "$(lua_quote "$command")"
  local output
  if output="$(hyprctl eval "$lua_command" 2>&1)" && [[ "$output" == ok ]]; then
    log "$label dispatch: ${output:-ok}"
  else
    log "error: $label dispatch failed: ${output:-no output}"
    printf 'error: failed to dispatch %s: %s\n' "$label" "${output:-no output}" >&2
    return 1
  fi
}

wait_for_wallpaperd() {
  local status_output=""
  for _ in {1..100}; do
    if status_output="$("$PLAINROOT_WALLPAPERD_BIN" --status 2>&1)" &&
        grep -Fq 'active config:' <<<"$status_output"; then
      log "Wallpaperd is ready"
      printf '%s\n' "$status_output" >> "$session_log"
      printf 'Wallpaperd is running in the nested session\n'
      return 0
    fi
    sleep 0.1
  done

  log "error: wallpaperd did not publish active runtime status"
  printf 'error: wallpaperd did not become ready; its startup log follows\n' >&2
  local wallpaperd_log="$XDG_RUNTIME_DIR/plainroot-wallpaperd.plainroot-debug.log"
  if [[ -f "$wallpaperd_log" ]]; then
    tail -n 40 "$wallpaperd_log" | tee -a "$session_log" >&2
  else
    printf 'error: wallpaperd did not create %s\n' "$wallpaperd_log" >&2
  fi
  return 1
}

if [[ "$skip_wallpaperd" == 1 ]]; then
  log "Skipping wallpaperd startup for app-only profile"
else
  wallpaperd_args=("$PLAINROOT_WALLPAPERD_BIN" --run --headless --debug)
  if [[ -n "${PLAINROOT_WALLPAPERD_CONFIG:-}" ]]; then
    wallpaperd_args+=(--config "$PLAINROOT_WALLPAPERD_CONFIG")
  fi
  launch_client wallpaperd "${wallpaperd_args[@]}"
  wait_for_wallpaperd
fi
if [[ -n "${PLAINROOT_DEBUG_APP_LAUNCHER:-}" ]]; then
  launch_client consumer "$PLAINROOT_DEBUG_APP_LAUNCHER"
fi
