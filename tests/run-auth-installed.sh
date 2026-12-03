#!/usr/bin/env bash
set -euo pipefail

desktop_root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
source "$desktop_root/scripts/workspace-paths.sh"
build_root="$(workspace_build_root "$desktop_root")"
use_workspace_libraries "$build_root"

auth_build="$API_BUILD_ROOT/plainroot-auth"
cli_build="$build_root/plainroot-cli"
fake_provider="$auth_build/libplainroot-auth-device-fixture.so"
if [[ ! -f "$fake_provider" || ! -x "$cli_build/plainroot-ctl" ]]; then
  printf 'error: build Plainroot Auth with tests and build plainroot-ctl first\n' >&2
  exit 1
fi

stage="$(mktemp -d)"
trap 'rm -rf -- "$stage"' EXIT
meson install -C "$auth_build" --no-rebuild --destdir "$stage"
meson install -C "$cli_build" --no-rebuild --destdir "$stage"

binary="$(find "$stage" -type f -name plainroot-ctl -print -quit)"
auth_library="$(find "$stage" -name libplainroot-auth.so.0 -print -quit)"
[[ -n "$binary" && -n "$auth_library" ]]
export LD_LIBRARY_PATH="${auth_library%/*}:${LD_LIBRARY_PATH}"
export XDG_DATA_HOME="$stage/empty" XDG_DATA_DIRS="$stage/empty"
export PYTHONPATH="$API_ROOT/plainroot-auth/tests" PYTHONDONTWRITEBYTECODE=1
export LC_ALL=C.UTF-8
dbus-run-session -- python3 "$desktop_root/tests/auth-installed-fixture.py" "$binary" "$fake_provider"
