#!/usr/bin/env bash
set -Eeuo pipefail

if [[ -z "${XDG_RUNTIME_DIR:-}" || ! -d "$XDG_RUNTIME_DIR" ]]; then
  printf 'error: XDG_RUNTIME_DIR is unavailable; run this in the same user session\n' >&2
  exit 1
fi
if ! command -v pgrep >/dev/null 2>&1; then
  printf 'error: pgrep is required to stop staged-session child processes\n' >&2
  exit 1
fi

control_dir="$XDG_RUNTIME_DIR/plainroot-staged-session"
pid_file="$control_dir/launcher.pid"
if [[ -L "$control_dir" || -L "$pid_file" ]]; then
  printf 'error: staged-session control path must not be a symlink\n' >&2
  exit 1
fi
if [[ -d "$control_dir" && "$(stat -c '%u' -- "$control_dir")" != "$UID" ]]; then
  printf 'error: staged-session control path is not owned by the current user\n' >&2
  exit 1
fi
if [[ ! -f "$pid_file" ]]; then
  printf 'No staged session is running.\n'
  exit 0
fi

session_pid="$(cat -- "$pid_file")"
if [[ ! "$session_pid" =~ ^[1-9][0-9]*$ ]] || \
   ! kill -0 "$session_pid" 2>/dev/null; then
  printf 'Removing stale staged-session record.\n'
  rm -f -- "$pid_file"
  exit 0
fi

cmdline="$(tr '\0' ' ' < "/proc/$session_pid/cmdline" 2>/dev/null || true)"
if [[ "$cmdline" != *"run-staged-session-launcher.sh"* ]]; then
  printf 'error: staged-session PID no longer matches its launcher; refusing to signal PID %s\n' \
    "$session_pid" >&2
  exit 1
fi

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
for process_pid in "${session_processes[@]}"; do
  if [[ "$process_pid" == "$BASHPID" ]]; then
    printf 'error: run just stop-staged-session from another terminal; this shell is inside the staged session\n' >&2
    exit 2
  fi
done
for process_pid in "${session_processes[@]}"; do
  kill -TERM "$process_pid" 2>/dev/null || true
done
kill -TERM "$session_pid" 2>/dev/null || true
for _ in {1..30}; do
  if [[ ! -e "$pid_file" ]]; then
    printf 'Staged session stopped; signalled %s child process(es).\n' \
      "${#session_processes[@]}"
    exit 0
  fi
  sleep 0.1
done
printf 'Stop requested; staged-session cleanup is still in progress.\n'
