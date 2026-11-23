#!/usr/bin/env bash
set -Eeuo pipefail

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
source "$ROOT_DIR/scripts/host-uri-opener.sh"
if ! in_staged_session; then
  exec "$ROOT_DIR/scripts/run-staged-session.sh" "$BASH" "${BASH_SOURCE[0]}" "$@"
fi

if (( $# == 0 )); then
  set -- 'about:debugging#/runtime/this-firefox'
fi

run_staged_firefox "$@"
