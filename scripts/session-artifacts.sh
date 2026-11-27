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

finish_session_result() {
  session_result finish "$PLAINROOT_SESSION_ARTIFACT_DIR" "$1" || true
}

report_session_ready() {
  [[ -z "${PLAINROOT_SESSION_ARTIFACT_DIR:-}" ]] || \
    session_result ready "$PLAINROOT_SESSION_ARTIFACT_DIR" "${1:-}" "${2:-}"
}

report_session_daemon() {
  [[ -z "${PLAINROOT_SESSION_ARTIFACT_DIR:-}" ]] || \
    session_result daemon "$PLAINROOT_SESSION_ARTIFACT_DIR" "$@"
}
