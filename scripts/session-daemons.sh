#!/usr/bin/env bash

source "$ROOT_DIR/scripts/session-daemon-options.sh"
source "$ROOT_DIR/scripts/session-artifacts.sh"

session_has_wayland() {
  local socket=${WAYLAND_DISPLAY:-wayland-0}
  [[ "$socket" == /* ]] || socket="$XDG_RUNTIME_DIR/$socket"
  [[ -S "$socket" ]]
}

session_daemon_log() {
  case "$1" in
    settingsd) printf '%s\n' "${session_settingsd_log:-$daemon_log_dir/${2##*/}.log}" ;;
    wallpaperd) printf '%s\n' "${session_wallpaperd_log:-$daemon_log_dir/${2##*/}.log}" ;;
    *) printf '%s/%s.log\n' "$daemon_log_dir" "${2##*/}" ;;
  esac
}

session_daemon_required() {
  [[ ",${PLAINROOT_SESSION_REQUIRED_DAEMONS:-none}," == *",$1,"* ]]
}

start_session_daemon() {
  local key=$1 executable=$2
  shift 2
  local name="${executable##*/}" log pid attempt response
  local names="${session_daemon_bus_names[$key]:-}"
  local bus_name="${names%% *}"
  log="$(session_daemon_log "$key" "$executable")"
  if [[ ! -f "$executable" || ! -x "$executable" ]]; then
    printf 'Executable is missing: %s\n' "$executable" > "$log"
    report_session_daemon "$key" missing "$log" executable-unavailable
    printf 'error: %s executable is missing; see %s\n' "$key" "$log" >&2
    return 1
  fi
  if [[ "$session_daemon_source" == staged ]] && ! check_staged_libraries "$executable" >"$log" 2>&1; then
    report_session_daemon "$key" failed "$log" library-check-failed
    printf 'error: staged dependency check failed for %s; see %s\n' "$key" "$log" >&2
    return 1
  fi

  "$executable" "$@" >"$log" 2>&1 &
  pid=$!
  session_daemon_pids+=("$pid")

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
    report_session_daemon "$key" ready "$log" "" || return 1
    printf 'Started %s (PID %s)\n' "$name" "$pid"
    return 0
  done

  printf 'error: %s did not become ready; see %s\n' "$name" "$log" >&2
  tail -n 12 -- "$log" >&2 || true
  kill -TERM "$pid" 2>/dev/null || true
  report_session_daemon "$key" failed "$log" not-ready
  return 1
}

start_optional_session_daemon() {
  local key=$1
  session_daemon_enabled "$key" || return 0
  if ! start_session_daemon "$@"; then
    if session_daemon_required "$key"; then
      printf 'error: required daemon %s did not become ready\n' "$key" >&2
      return 1
    fi
    printf 'warning: continuing the session without %s\n' "$key" >&2
  fi
}

configure_session_daemon_binaries() {
  session_daemon_source=$1
  local root=$2
  declare -gA session_daemon_bin
  if [[ "$session_daemon_source" == staged ]]; then
    session_daemon_bin=(
      [settingsd]="$root/bin/plainroot-settingsd"
      [notificationsd]="$root/bin/plainroot-notificationsd"
      [storaged]="$root/bin/plainroot-storaged"
      [networkd]="$root/bin/plainroot-networkd"
      [wallpaperd]="$root/bin/plainroot-wallpaperd"
      [pluginsd]="$root/bin/plainroot-pluginsd"
      [filechooser]="$root/libexec/plainroot-filechooser-portal"
    )
  else
    session_daemon_bin=(
      [settingsd]="$root/plainroot-settingsd/plainroot-settingsd"
      [notificationsd]="$root/plainroot-notifications/plainroot-notificationsd"
      [storaged]="$root/plainroot-storaged/plainroot-storaged"
      [networkd]="$root/plainroot-storaged/plainroot-networkd"
      [wallpaperd]="$root/plainroot-wallpaperd/plainroot-wallpaperd"
      [pluginsd]="$root/plainroot-plugins/plainroot-pluginsd"
      [filechooser]="$root/plainroot-filechooser/plainroot-filechooser-portal"
    )
  fi
}

start_selected_settingsd() {
  if session_daemon_enabled settingsd; then
    start_session_daemon settingsd "${session_daemon_bin[settingsd]}"
  fi
}

start_selected_session_daemons() {
  local -a wallpaper_args=(--run)
  if [[ -n "${session_wallpaperd_log:-}" ]]; then
    wallpaper_args+=(--debug)
  fi
  local -a notification_args=(--run)
  local has_wayland=false
  if session_has_wayland; then
    has_wayland=true
  else
    notification_args+=(--no-display)
  fi

  start_optional_session_daemon notificationsd "${session_daemon_bin[notificationsd]}" "${notification_args[@]}"
  start_optional_session_daemon storaged "${session_daemon_bin[storaged]}" --session

  if session_daemon_enabled networkd; then
    # Both Networkd bus connections still use the private D-Bus address.
    mkdir -m 700 -- "$session_root/network-runtime"
    XDG_RUNTIME_DIR="$session_root/network-runtime" \
      start_optional_session_daemon networkd "${session_daemon_bin[networkd]}"
  fi

  if [[ "$has_wayland" == true ]]; then
    start_optional_session_daemon wallpaperd "${session_daemon_bin[wallpaperd]}" "${wallpaper_args[@]}"
    start_optional_session_daemon pluginsd "${session_daemon_bin[pluginsd]}" --run
    start_optional_session_daemon filechooser "${session_daemon_bin[filechooser]}"
  else
    local key log failed=0
    for key in wallpaperd pluginsd filechooser; do
      if session_daemon_enabled "$key"; then
        log="$(session_daemon_log "$key" "${session_daemon_bin[$key]}")"
        printf 'No Wayland socket is available.\n' > "$log"
        report_session_daemon "$key" missing "$log" no-wayland-socket
        if session_daemon_required "$key"; then
          printf 'error: required daemon %s needs a Wayland socket; see %s\n' "$key" "$log" >&2
          failed=1
        else
          printf 'Skipping %s: no Wayland socket\n' "$key"
        fi
      fi
    done
    return "$failed"
  fi
}

stop_session_daemons() {
  local index
  for ((index = ${#session_daemon_pids[@]} - 1; index >= 0; index--)); do
    kill -TERM "${session_daemon_pids[index]}" 2>/dev/null || true
  done
  for ((index = ${#session_daemon_pids[@]} - 1; index >= 0; index--)); do
    wait "${session_daemon_pids[index]}" 2>/dev/null || true
  done
}
