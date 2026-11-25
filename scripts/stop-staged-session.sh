#!/usr/bin/env bash
set -Eeuo pipefail

if [[ -z "${XDG_RUNTIME_DIR:-}" || ! -d "$XDG_RUNTIME_DIR" ]]; then
  printf 'error: XDG_RUNTIME_DIR is unavailable; run this in the same user session\n' >&2
  exit 1
fi
for tool in flock pgrep; do
  if ! command -v "$tool" >/dev/null 2>&1; then
    printf 'error: %s is required to stop a staged session\n' "$tool" >&2
    exit 1
  fi
done

control_dir="$XDG_RUNTIME_DIR/plainroot-staged-session"
pid_file="$control_dir/launcher.pid"
lock_file="$control_dir/lock"
if [[ -L "$control_dir" || -L "$pid_file" || -L "$lock_file" ]]; then
  printf 'error: staged-session control path must not be a symlink\n' >&2
  exit 1
fi
if [[ -d "$control_dir" && "$(stat -c '%u' -- "$control_dir")" != "$UID" ]]; then
  printf 'error: staged-session control path is not owned by the current user\n' >&2
  exit 1
fi
if [[ ! -f "$lock_file" ]]; then
  printf 'No staged session is running.\n'
  exit 0
fi
exec {session_lock}<"$lock_file"
if flock -n "$session_lock"; then
  rm -f -- "$pid_file"
  printf 'No staged session is running.\n'
  exit 0
fi

read_process_stat() {
  local pid=$1 stat_line
  { IFS= read -r stat_line < "/proc/$pid/stat"; } 2>/dev/null || return 1
  # The command name in parentheses may itself contain spaces or parentheses.
  read -ra process_fields <<< "${stat_line##*) }"
}

process_identity() {
  local -a process_fields
  read_process_stat "$1" || return 1
  [[ "${process_fields[0]:-Z}" != Z && -n "${process_fields[19]:-}" ]] || return 1
  printf '%s\n' "${process_fields[19]}"
}

session_pid="$(cat -- "$pid_file" 2>/dev/null || true)"
if [[ ! "$session_pid" =~ ^[1-9][0-9]*$ ]] ||
    ! launcher_identity="$(process_identity "$session_pid")"; then
  printf 'error: staged session is starting or stopping; retry shortly\n' >&2
  exit 1
fi
cmdline="$(tr '\0' ' ' < "/proc/$session_pid/cmdline" 2>/dev/null || true)"
if [[ "$cmdline" != *"run-staged-session-launcher.sh"* ]]; then
  printf 'error: staged-session PID no longer matches its launcher; refusing to signal PID %s\n' \
    "$session_pid" >&2
  exit 1
fi

# Check ancestry before collecting descendants so the collector cannot
# encounter its own process substitution when invoked from the staged shell.
caller_pid=$BASHPID
while ((caller_pid > 1)); do
  if [[ "$caller_pid" == "$session_pid" ]]; then
    printf 'error: run just stop-staged-session from another terminal; this shell is inside the staged session\n' >&2
    exit 2
  fi
  read_process_stat "$caller_pid" || break
  caller_pid=${process_fields[1]}
done

collect_descendants() {
  local parent_pid=$1
  local child_pid
  local -a children=()
  mapfile -t children < <(pgrep -P "$parent_pid" 2>/dev/null || true)
  for child_pid in "${children[@]}"; do
    collect_descendants "$child_pid"
    printf '%s\n' "$child_pid"
  done
}

mapfile -t session_processes < <(collect_descendants "$session_pid")
declare -A identities=()
for process_pid in "${session_processes[@]}"; do
  if identity="$(process_identity "$process_pid")"; then
    identities[$process_pid]=$identity
  fi
done
identities[$session_pid]=$launcher_identity
session_processes+=("$session_pid")

process_is_running() {
  local pid=$1 identity
  [[ -n "${identities[$pid]:-}" ]] &&
    identity="$(process_identity "$pid")" &&
    [[ "$identity" == "${identities[$pid]}" ]]
}

for process_pid in "${session_processes[@]}"; do
  if process_is_running "$process_pid"; then
    kill -TERM "$process_pid" 2>/dev/null || true
  fi
done
for _ in {1..50}; do
  running=0
  for process_pid in "${session_processes[@]}"; do
    if process_is_running "$process_pid"; then
      running=$((running + 1))
    fi
  done
  if ((running == 0)) && flock -n "$session_lock"; then
    if [[ "$(cat -- "$pid_file" 2>/dev/null || true)" == "$session_pid" ]]; then
      rm -f -- "$pid_file"
    fi
    printf 'Staged session stopped.\n'
    exit 0
  fi
  sleep 0.1
done
printf 'error: staged session did not stop within 5 seconds\n' >&2
exit 1
