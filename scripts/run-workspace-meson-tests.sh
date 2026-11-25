#!/usr/bin/env bash
set -Eeuo pipefail

if (($# < 2)); then
  printf 'Usage: %s PROJECT TEST [TEST ...]\n' "${0##*/}" >&2
  exit 2
fi

root_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
source "$root_dir/scripts/workspace-paths.sh"
build_root="$(workspace_build_root "$root_dir")"
project=$1
shift

use_workspace_libraries "$build_root"
exec meson test --no-rebuild --print-errorlogs -C "$build_root/$project" -- "$@"
