#!/usr/bin/env bash
set -Eeuo pipefail

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
source "$ROOT_DIR/scripts/session-preflight.sh"

case "${1:-}" in
  --help|-h)
    printf 'Usage: %s [--json]\n' "${0##*/}"
    exit 0 ;;
  ""|--json) (($# <= 1)) || exit 2 ;;
  *) printf 'error: expected --json or --help\n' >&2; exit 2 ;;
esac
session_existing_only=1
resolve_session_preparation staged
first_missing="$(workspace_first_unconfigured_project "$build_root")" || true
python3 "$ROOT_DIR/scripts/session-result.py" doctor "${1:-}" "$build_root" \
  "$first_missing" "$stage_prefix"
