#!/usr/bin/env bash
set -Eeuo pipefail

if (($# < 4)); then
  printf 'Usage: %s SESSION_DIR ENVIRONMENT_FILE LAUNCHER_PID PROGRAM [ARG ...]\n' "${0##*/}" >&2
  exit 2
fi

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
source "$ROOT_DIR/scripts/staged-session-environment.sh"
source "$ROOT_DIR/scripts/staged-program.sh"
source "$ROOT_DIR/scripts/session-daemons.sh"
session_root=$1
environment_file=$2
launcher_pid=$3
shift 3
app=("$@")

export XDG_CONFIG_HOME="$session_root/config"
export XDG_DATA_HOME="$session_root/data"
export XDG_CACHE_HOME="$session_root/cache"
export XDG_STATE_HOME="$session_root/state"
# Share GSettings between session apps while keeping all writes in this
# session's temporary XDG config directory, away from the host settings.
export GSETTINGS_BACKEND=keyfile
mkdir -p "$XDG_CONFIG_HOME" "$XDG_DATA_HOME" "$XDG_CACHE_HOME" "$XDG_STATE_HOME"

daemon_log_dir="$PLAINROOT_SESSION_ARTIFACT_DIR"
mkdir -p -- "$daemon_log_dir"
session_daemon_selection=${PLAINROOT_STAGED_DAEMONS:-all}
configure_session_daemon_binaries staged "$PLAINROOT_STAGED_PREFIX"
session_daemon_pids=()
cleanup_daemons() {
  local status=$?
  trap - EXIT
  trap '' INT TERM
  stop_session_daemons
  exit "$status"
}
trap cleanup_daemons EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

printf 'Staged daemon logs: %s\n' "$daemon_log_dir"
export PLAINROOT_WALLPAPERD_INSTANCE_ID="staged-${session_root##*.}"
start_selected_settingsd
start_selected_session_daemons
publish_staged_session_environment "$session_root" "$environment_file" "$launcher_pid"
report_session_ready
"${app[@]}"
