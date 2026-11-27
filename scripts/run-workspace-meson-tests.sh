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
test_metadata="$project_build/meson-info/intro-tests.json"
if [[ ! -f "$test_metadata" || ! -f "$project_build/build.ninja" ]]; then
  printf 'error: test metadata or build files are missing for %s; run just build first\n' "$project" >&2
  exit 1
fi
if ((list_tests)); then
  python3 - "$test_metadata" "${1:-}" <<'PYTHON'
import json
import sys
from pathlib import Path

tests = json.loads(Path(sys.argv[1]).read_text())
if sys.argv[2] == "--json":
    print(json.dumps([{"name": test["name"], "suite": test["suite"]} for test in tests], indent=2))
else:
    for test in tests:
        print(test["name"])
PYTHON
  exit
fi

use_workspace_libraries "$build_root"
arguments=(--no-rebuild --print-errorlogs -C "$project_build")
if (($#)); then arguments+=(-- "$@"); fi
printf 'Meson test logs: %s/meson-logs/\n' "$project_build" >&2
exec meson test "${arguments[@]}"
