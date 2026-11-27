#!/usr/bin/env bash

source "$(dirname -- "${BASH_SOURCE[0]}")/staged-session-daemon-options.sh"

staged_session_has_wayland() {
  local socket=${WAYLAND_DISPLAY:-wayland-0}
  [[ "$socket" == /* ]] || socket="$XDG_RUNTIME_DIR/$socket"
  [[ -S "$socket" ]]
}

start_staged_daemon() {
  local key=$1 executable=$2
  shift 2
  local name="${executable##*/}" log pid attempt response
  local names="${staged_daemon_bus_names[$key]:-}"
  local bus_name="${names%% *}"
  log="$daemon_log_dir/$name.log"
  check_staged_libraries "$executable" || return 1

  "$executable" "$@" >"$log" 2>&1 &
  pid=$!
  staged_daemon_pids+=("$pid")

  for ((attempt = 0; attempt < 50; attempt++)); do
    kill -0 "$pid" 2>/dev/null || break
    if [[ -n "$bus_name" ]]; then
      if ! response="$(gdbus call --session --timeout 1 --dest org.freedesktop.DBus \
          --object-path /org/freedesktop/DBus \
          --method org.freedesktop.DBus.NameHasOwner "$bus_name" 2>/dev/null)" ||
          [[ "$response" != '(true,)' ]]; then
        sleep 0.1
        continue
      fi
    elif ! "$executable" --status >/dev/null 2>&1; then
      # Wallpaperd reports its running instance through a namespaced PID file.
      sleep 0.1
      continue
    fi
    printf 'Started %s (PID %s)\n' "$name" "$pid"
    return 0
  done

  printf 'error: %s did not become ready; see %s\n' "$name" "$log" >&2
  tail -n 12 -- "$log" >&2 || true
  kill -TERM "$pid" 2>/dev/null || true
  return 1
}

start_optional_staged_daemon() {
  local key=$1 executable=$2
  staged_daemon_enabled "$key" || return 0
  if [[ ! -x "$executable" ]]; then
    printf 'Skipping %s: executable is missing from the stage\n' "${executable##*/}"
  elif ! start_staged_daemon "$@"; then
    printf 'warning: continuing the staged session without %s\n' "${executable##*/}" >&2
  fi
}

start_staged_daemons() {
  local bin="$PLAINROOT_STAGED_PREFIX/bin"
  local -a notification_args=(--run)
  local has_wayland=false
  if staged_session_has_wayland; then
    has_wayland=true
  else
    notification_args+=(--no-display)
  fi

  if staged_daemon_enabled settingsd; then
    start_staged_daemon settingsd "$bin/plainroot-settingsd"
  fi
  start_optional_staged_daemon notificationsd "$bin/plainroot-notificationsd" "${notification_args[@]}"
  start_optional_staged_daemon storaged "$bin/plainroot-storaged" --session

  if staged_daemon_enabled networkd; then
    # Both Networkd bus connections still use the private D-Bus address.
    mkdir -m 700 -- "$session_root/network-runtime"
    XDG_RUNTIME_DIR="$session_root/network-runtime" \
      start_optional_staged_daemon networkd "$bin/plainroot-networkd"
  fi

  export PLAINROOT_WALLPAPERD_INSTANCE_ID="staged-${session_root##*.}"
  if [[ "$has_wayland" == true ]]; then
    start_optional_staged_daemon wallpaperd "$bin/plainroot-wallpaperd" --run
    start_optional_staged_daemon pluginsd "$bin/plainroot-pluginsd" --run
    start_optional_staged_daemon filechooser "$PLAINROOT_STAGED_PREFIX/libexec/plainroot-filechooser-portal"
  else
    local key
    for key in wallpaperd pluginsd filechooser; do
      if staged_daemon_enabled "$key"; then
        printf 'Skipping %s: no Wayland socket\n' "$key"
      fi
    done
  fi
}

cleanup_staged_daemons() {
  local status=$? index
  trap - EXIT
  trap '' INT TERM
  for ((index = ${#staged_daemon_pids[@]} - 1; index >= 0; index--)); do
    kill -TERM "${staged_daemon_pids[index]}" 2>/dev/null || true
  done
  for ((index = ${#staged_daemon_pids[@]} - 1; index >= 0; index--)); do
    wait "${staged_daemon_pids[index]}" 2>/dev/null || true
  done
  exit "$status"
}
