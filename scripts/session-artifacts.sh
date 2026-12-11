#!/usr/bin/env bash

session_result() {
  python3 "$ROOT_DIR/scripts/session-result.py" "$@"
}

begin_session_result() {
  local kind=$1 directory=$2 root=$3 prefix=$4 launcher_pid=$BASHPID
  PLAINROOT_SESSION_ARTIFACT_DIR="$(session_result start "$kind" "$directory" \
    "$launcher_pid" "$root" "$prefix" "$session_daemon_selection" "${PLAINROOT_SESSION_REQUIRED_DAEMONS:-none}")"
  PLAINROOT_SESSION_RUN_ID="$(python3 -c 'import json,sys; print(json.load(sys.stdin)["run_id"])' \
    < "$PLAINROOT_SESSION_ARTIFACT_DIR/run.json")"
  export PLAINROOT_SESSION_ARTIFACT_DIR PLAINROOT_SESSION_RUN_ID
  printf 'Session %s artifacts: %s\n' "$PLAINROOT_SESSION_RUN_ID" "$PLAINROOT_SESSION_ARTIFACT_DIR"
}

remove_session_runtime() {
  local runtime=$1 attempt
  [[ -n "$runtime" ]] || return 0
  # D-Bus activated services can still be releasing mounts after the bus exits.
  for attempt in {1..20}; do
    if rm -rf --one-file-system -- "$runtime" 2>/dev/null; then return 0; fi
    sleep 0.05
  done
  rm -rf --one-file-system -- "$runtime"
}

finish_session_result() {
  local status=$1 runtime=$2
  trap - EXIT
  trap '' INT TERM
  if ! remove_session_runtime "$runtime" && ((status == 0)); then
    status=1
  fi
  session_result finish "$PLAINROOT_SESSION_ARTIFACT_DIR" "$status" || true
  exit "$status"
}

report_session_ready() {
  [[ -z "${PLAINROOT_SESSION_ARTIFACT_DIR:-}" ]] || \
    session_result ready "$PLAINROOT_SESSION_ARTIFACT_DIR" "${1:-}" "${2:-}"
}

report_session_daemon() {
  [[ -z "${PLAINROOT_SESSION_ARTIFACT_DIR:-}" ]] || \
    session_result daemon "$PLAINROOT_SESSION_ARTIFACT_DIR" "$@"
}
