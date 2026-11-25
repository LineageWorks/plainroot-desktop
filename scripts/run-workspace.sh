#!/usr/bin/env bash
set -Eeuo pipefail

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
source "$ROOT_DIR/scripts/workspace-paths.sh"
build_root="$(workspace_build_root "$ROOT_DIR")"

locale_args=()
if [[ "${1:-}" == --locale && $# -ge 4 ]]; then
  locale_dir=$3
  if [[ -n "$locale_dir" ]]; then
    locale_dir="$build_root/$locale_dir"
  fi
  locale_args=("$ROOT_DIR/scripts/run-localized.sh" "$2" "$locale_dir")
  shift 3
fi
if (($# == 0)) || [[ "$1" == --* ]]; then
  printf 'Usage: %s [--locale LOCALE LOCALE_DIR] BUILD_RELATIVE_PROGRAM [ARG ...]\n' "${0##*/}" >&2
  exit 2
fi

program="$build_root/$1"
shift
if [[ ! -f "$program" || ! -x "$program" ]]; then
  printf 'error: workspace executable is missing: %s\nRun just build first.\n' "$program" >&2
  exit 1
fi
use_workspace_libraries "$build_root"
exec "${locale_args[@]}" "$program" "$@"
