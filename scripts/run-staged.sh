#!/usr/bin/env bash
set -Eeuo pipefail

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
STAGE_ROOT="${LATTICE_STAGE_ROOT:-$ROOT_DIR/.stage}"
PREFIX="${LATTICE_PREFIX:-/usr}"
LATTICE_STAGE="${LATTICE_STAGE:-1}"

if (($# == 0)); then
  printf 'Usage: %s PROGRAM [ARG ...]\n' "${0##*/}" >&2
  exit 2
fi
if [[ "$LATTICE_STAGE" != "0" && "$LATTICE_STAGE" != "1" ]]; then
  printf 'error: LATTICE_STAGE must be 0 or 1\n' >&2
  exit 2
fi
if [[ "$STAGE_ROOT" != /* ]]; then
  STAGE_ROOT="$ROOT_DIR/$STAGE_ROOT"
fi

"$ROOT_DIR/scripts/update-repos-if-requested.sh"

printf '==> Preparing the workspace build\n'
"$ROOT_DIR/scripts/workspace.sh" build-if-needed
if [[ "$LATTICE_STAGE" == "1" ]]; then
  printf '==> Refreshing the staged prefix\n'
  "$ROOT_DIR/scripts/workspace.sh" stage-only
else
  printf '==> Reusing the existing staged prefix (LATTICE_STAGE=0)\n'
fi

STAGED_PREFIX="$STAGE_ROOT/${PREFIX#/}"
if [[ ! -d "$STAGED_PREFIX" ]]; then
  printf 'error: staged prefix is missing: %s\n' \
    "$STAGED_PREFIX" >&2
  exit 1
fi

library_paths=()
for directory in "$STAGED_PREFIX/lib" "$STAGED_PREFIX/lib64" \
                 "$STAGED_PREFIX"/lib/*-linux-gnu; do
  [[ -d "$directory" ]] && library_paths+=("$directory")
done
staged_library_path="$(IFS=:; printf '%s' "${library_paths[*]}")"

export PATH="$STAGED_PREFIX/bin:$PATH"
export LD_LIBRARY_PATH="${staged_library_path}${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
export XDG_DATA_DIRS="$STAGED_PREFIX/share:${XDG_DATA_DIRS:-/usr/local/share:/usr/share}"
export XDG_CONFIG_DIRS="$STAGED_PREFIX/etc/xdg:${XDG_CONFIG_DIRS:-/etc/xdg}"
if [[ -d "$STAGED_PREFIX/share/glib-2.0/schemas" ]]; then
  export GSETTINGS_SCHEMA_DIR="$STAGED_PREFIX/share/glib-2.0/schemas"
fi

if [[ "$1" != /* ]]; then
  set -- "$ROOT_DIR/$1" "${@:2}"
fi
exec "$@"
