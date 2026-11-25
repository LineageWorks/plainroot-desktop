#!/usr/bin/env bash

staged_session_has_wayland() {
  local socket=${WAYLAND_DISPLAY:-wayland-0}
  [[ "$socket" == /* ]] || socket="$XDG_RUNTIME_DIR/$socket"
  [[ -S "$socket" ]]
}

start_staged_daemon() {
  local executable=$1 bus_name=$2
  shift 2
  local name="${executable##*/}" log pid attempt response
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
  local executable=$1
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

  start_staged_daemon "$bin/plainroot-settingsd" org.plainroot.Settingsd
  start_optional_staged_daemon "$bin/plainroot-notificationsd" org.freedesktop.Notifications \
    "${notification_args[@]}"
  start_optional_staged_daemon "$bin/plainroot-storaged" org.plainroot.Storaged --session

  # Give Networkd its own mountpoint root. Both bus connections still use
  # DBUS_SESSION_BUS_ADDRESS from dbus-run-session.
  mkdir -m 700 -- "$session_root/network-runtime"
  XDG_RUNTIME_DIR="$session_root/network-runtime" \
    start_optional_staged_daemon "$bin/plainroot-networkd" org.plainroot.Networkd

  if [[ "$has_wayland" == true ]]; then
    export PLAINROOT_WALLPAPERD_INSTANCE_ID="staged-${session_root##*.}"
    start_optional_staged_daemon "$bin/plainroot-wallpaperd" '' --run
    start_optional_staged_daemon "$bin/plainroot-pluginsd" org.plainroot.Plugins --run
    start_optional_staged_daemon "$PLAINROOT_STAGED_PREFIX/libexec/plainroot-filechooser-portal" \
      org.freedesktop.impl.portal.desktop.plainroot
  else
    printf 'No Wayland socket; skipping Wallpaperd, Pluginsd, and FileChooser\n'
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
