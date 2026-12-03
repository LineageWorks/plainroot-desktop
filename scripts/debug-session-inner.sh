#!/usr/bin/env bash
set -Eeuo pipefail

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
source "$ROOT_DIR/scripts/session-daemons.sh"
build_root=$1
daemon_log_dir=$2
session_daemon_selection=$PLAINROOT_DEBUG_DAEMONS
configure_session_daemon_binaries workspace "$build_root"
session_daemon_bin[settingsd]=$3
session_daemon_bin[wallpaperd]=$4
hyprland_bin=$5
hyprland_config=$6
nested_pid_file=$7
session_root=$XDG_RUNTIME_DIR
session_wallpaperd_log="$daemon_log_dir/wallpaperd.log"
session_daemon_pids=()
hyprland_pid=""

cleanup_debug_clients() {
  local status=$?
  trap - EXIT
  trap '' INT TERM
  stop_session_daemons
  if [[ -n "$hyprland_pid" ]]; then
    kill -TERM "$hyprland_pid" 2>/dev/null || true
    wait "$hyprland_pid" 2>/dev/null || true
  fi
  exit "$status"
}
trap cleanup_debug_clients EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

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
  printf 'Launching %s\n' "$label" >> "$PLAINROOT_DEBUG_SESSION_LOG"
  local lua_command
  printf -v lua_command 'hl.dispatch(hl.dsp.exec_cmd(%s))' "$(lua_quote "$command")"
  local output
  if output="$(hyprctl eval "$lua_command" 2>&1)" && [[ "$output" == ok ]]; then
    printf '%s dispatch: %s\n' "$label" "${output:-ok}" >> "$PLAINROOT_DEBUG_SESSION_LOG"
  else
    printf 'error: failed to dispatch %s: %s\n' "$label" "${output:-no output}" >&2
    return 1
  fi
}

start_selected_settingsd
host_workspace=${8:-}
compositor_env=()
if [[ -n "$host_workspace" ]]; then
  # Only the primary nested output maps a host window. Extra outputs are headless.
  # Fetch its one-shot Hyprland exec rule while retaining our private D-Bus,
  # environment, log descriptors, and supervision of the compositor process.
  host_runtime=$9
  host_instance=${10}
  width=${11}
  height=${12}
  token_file="$session_root/host-exec-token"
  quoted_path=$(python3 -c 'import shlex,sys; print(shlex.quote(sys.argv[1]))' "$token_file")
  command="printf '%s\\n' \"\${HL_EXEC_RULE_TOKEN:?}\" > $quoted_path"
  rules="workspace=$(lua_quote "$host_workspace silent"), no_initial_focus=true"
  if [[ -n "$width" ]]; then
    rules+=", float=true, center=true, size=$(lua_quote "$width $height")"
  fi
  reply=$(XDG_RUNTIME_DIR="$host_runtime" HYPRLAND_INSTANCE_SIGNATURE="$host_instance" hyprctl eval \
    "hl.dispatch(hl.dsp.exec_cmd($(lua_quote "$command"), {$rules}))")
  if [[ $reply != ok ]]; then printf 'error: host workspace rule: %s\n' "$reply" >&2; exit 1; fi
  for _ in {1..100}; do
    [[ -s "$token_file" ]] && break
    sleep 0.05
  done
  if ! IFS= read -r token < "$token_file" || [[ -z "$token" ]]; then
    printf 'error: host did not provide the debug workspace launch token\n' >&2
    exit 1
  fi
  compositor_env=(-u HL_INITIAL_WORKSPACE_TOKEN "HL_EXEC_RULE_TOKEN=$token")
fi
env "${compositor_env[@]}" "$hyprland_bin" --config "$hyprland_config" &
hyprland_pid=$!
printf '%s\n' "$hyprland_pid" > "$nested_pid_file"

ready_file="$XDG_RUNTIME_DIR/debug-monitors.ready"
for _ in {1..100}; do
  [[ ! -s "$ready_file" ]] || break
  if ! kill -0 "$hyprland_pid" 2>/dev/null; then
    wait "$hyprland_pid"
    printf 'error: nested Hyprland exited before its monitors were ready\n' >&2
    exit 1
  fi
  sleep 0.1
done
if [[ ! -s "$ready_file" ]]; then
  printf 'error: nested Hyprland did not finish monitor setup; see %s\n' "$PLAINROOT_DEBUG_SESSION_LOG" >&2
  exit 1
fi
mapfile -t monitor_info < "$ready_file"
wayland_display=${monitor_info[0]:-}
instance_signature=${monitor_info[1]:-}
if [[ ! "$wayland_display" =~ ^wayland-[0-9]+$ || ! "$instance_signature" =~ ^[A-Za-z0-9_]+$ ||
      ! -S "$XDG_RUNTIME_DIR/$wayland_display" ||
      ! -S "$XDG_RUNTIME_DIR/hypr/$instance_signature/.socket.sock" ]]; then
  printf 'error: nested monitor setup did not report owned Wayland and Hyprland sockets\n' >&2
  exit 1
fi
export WAYLAND_DISPLAY="$wayland_display" HYPRLAND_INSTANCE_SIGNATURE="$instance_signature"
export XDG_CURRENT_DESKTOP=Hyprland XDG_SESSION_TYPE=wayland
export PIPEWIRE_RUNTIME_DIR="$PLAINROOT_DEBUG_PIPEWIRE_RUNTIME_DIR"

start_selected_session_daemons
if [[ -n "${PLAINROOT_DEBUG_APP_LAUNCHER:-}" ]]; then
  launch_client consumer "$PLAINROOT_DEBUG_APP_LAUNCHER"
fi

report_session_ready "$XDG_RUNTIME_DIR" "$wayland_display"
wait "$hyprland_pid"
hyprland_pid=""
