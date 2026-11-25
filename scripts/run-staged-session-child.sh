#!/usr/bin/env bash
set -Eeuo pipefail

if (($# < 5)); then
  printf 'Usage: %s SESSION_DIR ENVIRONMENT_FILE LAUNCHER_PID SETTINGSD PROGRAM [ARG ...]\n' "${0##*/}" >&2
  exit 2
fi

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
source "$ROOT_DIR/scripts/staged-session-environment.sh"
session_root=$1
environment_file=$2
launcher_pid=$3
settingsd_bin=$4
shift 4
app=("$@")

export XDG_CONFIG_HOME="$session_root/config"
export XDG_DATA_HOME="$session_root/data"
export XDG_CACHE_HOME="$session_root/cache"
export XDG_STATE_HOME="$session_root/state"
# Share GSettings between session apps while keeping all writes in this
# session's temporary XDG config directory, away from the host settings.
export GSETTINGS_BACKEND=keyfile
mkdir -p "$XDG_CONFIG_HOME" "$XDG_DATA_HOME" "$XDG_CACHE_HOME" "$XDG_STATE_HOME"

"$settingsd_bin" &
settingsd_pid=$!
cleanup_settingsd() {
  status=$?
  trap - EXIT
  kill "$settingsd_pid" 2>/dev/null || true
  wait "$settingsd_pid" 2>/dev/null || true
  exit "$status"
}
trap cleanup_settingsd EXIT

ready=false
for _ in {1..50}; do
  if ! kill -0 "$settingsd_pid" 2>/dev/null; then
    printf 'error: staged settingsd exited during startup\n' >&2
    exit 1
  fi
  if gdbus call --session --dest org.freedesktop.DBus \
      --object-path /org/freedesktop/DBus \
      --method org.freedesktop.DBus.NameHasOwner org.plainroot.Settingsd \
      2>/dev/null | grep -Fq '(true,)'; then
    ready=true
    break
  fi
  sleep 0.1
done
if [[ "$ready" != true ]]; then
  printf 'error: staged settingsd did not acquire its D-Bus name\n' >&2
  exit 1
fi

publish_staged_session_environment "$session_root" "$environment_file" "$launcher_pid"
"${app[@]}"
