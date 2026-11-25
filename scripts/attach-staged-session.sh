#!/usr/bin/env bash
set -Eeuo pipefail

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
source "$ROOT_DIR/scripts/staged-session-environment.sh"
source "$ROOT_DIR/scripts/staged-program.sh"

fail() {
  printf 'error: %s\n' "$1" >&2
  exit 1
}

if [[ -z "${XDG_RUNTIME_DIR:-}" || ! -d "$XDG_RUNTIME_DIR" || ! -O "$XDG_RUNTIME_DIR" ]]; then
  fail 'an owned XDG_RUNTIME_DIR is required to attach to a staged session'
fi
control_dir="$XDG_RUNTIME_DIR/plainroot-staged-session"
lock_file="$control_dir/lock"
pid_file="$control_dir/launcher.pid"
environment_file="$control_dir/attach.env"

if [[ ! -d "$control_dir" || ! -f "$lock_file" ]]; then
  fail 'no staged session is running. Run just staged-session first.'
fi
if [[ ! -O "$control_dir" || ! -O "$lock_file" || -L "$control_dir" || -L "$lock_file" ]]; then
  fail 'staged-session control files must be owned by the current user and must not be symlinks'
fi
command -v flock >/dev/null 2>&1 || fail 'flock is required to attach to a staged session'
gdbus_bin="$(type -P gdbus)" || fail 'gdbus is required to attach to a staged session'
exec {session_lock}<"$lock_file"
if flock -n "$session_lock"; then
  fail 'no staged session is running. Run just staged-session first.'
fi

if [[ ! -f "$pid_file" || ! -O "$pid_file" || -L "$pid_file" ]] ||
    ! { IFS= read -r launcher_pid < "$pid_file"; } 2>/dev/null ||
    [[ ! "$launcher_pid" =~ ^[1-9][0-9]*$ ]] || ! kill -0 "$launcher_pid" 2>/dev/null; then
  fail 'the staged session is starting or stopping. Try again shortly.'
fi
if [[ ! -f "$environment_file" || ! -O "$environment_file" || -L "$environment_file" ]] ||
    ! { mapfile -d '' -t snapshot < "$environment_file"; } 2>/dev/null; then
  fail 'no attachment information is available yet. If the session predates this command, restart it.'
fi
if [[ "${snapshot[0]:-}" != "$launcher_pid" ]] ||
    ! restore_staged_session_environment "${snapshot[@]:1}" ||
    [[ -z "${DBUS_SESSION_BUS_ADDRESS:-}" || ! -d "${PLAINROOT_STAGED_PREFIX:-}" ]]; then
  fail 'the staged session environment is unavailable or has changed'
fi

if ! result="$("$gdbus_bin" call --address "$DBUS_SESSION_BUS_ADDRESS" --timeout 2 \
    --dest org.freedesktop.DBus --object-path /org/freedesktop/DBus \
    --method org.freedesktop.DBus.NameHasOwner org.plainroot.Settingsd 2>/dev/null)" ||
    [[ "$result" != '(true,)' ]] ||
    ! { IFS= read -r active_pid < "$pid_file"; } 2>/dev/null ||
    [[ "$active_pid" != "$launcher_pid" ]]; then
  fail 'the staged Settingsd session is no longer ready'
fi
exec {session_lock}<&-

if (($# == 0)); then
  set -- bash --noprofile --norc -i
fi
prepare_staged_program "$ROOT_DIR" "$@"
exec "${staged_command[@]}"
