#!/usr/bin/env bash
set -Eeuo pipefail

usage() {
  printf 'Usage: %s PROJECT [TEST ...] or %s --list PROJECT [--json]\n' "${0##*/}" "${0##*/}"
}

if (($# == 0)); then usage >&2; exit 2; fi
if [[ "$1" == --help ]]; then usage; exit 0; fi
list_tests=0
if [[ "$1" == --list ]]; then
  list_tests=1
  shift
  if (($# < 1 || $# > 2)) || [[ ${2:-} != --json && -n ${2:-} ]]; then
    usage >&2
    exit 2
  fi
fi

root_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
source "$root_dir/scripts/workspace-paths.sh"
build_root="$(workspace_build_root "$root_dir")"
project=$1
shift

if [[ " ${PROJECTS[*]} " != *" $project "* || ! "$project" =~ ^plainroot-[a-z-]+$ ]]; then
  printf 'error: unknown workspace project: %s\n' "$project" >&2
  exit 2
fi
project_build="$build_root/$project"
test_runner="$(plainroot_shared_script "$root_dir" bin/meson-tests)"
if ((list_tests)); then
  exec "$test_runner" --list "$project_build" "$@"
fi
use_workspace_libraries "$build_root"
exec "$test_runner" "$project_build" "$@"
