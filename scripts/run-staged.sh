#!/usr/bin/env bash
set -Eeuo pipefail

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
STAGE_ROOT="${LATTICE_STAGE_ROOT:-$ROOT_DIR/.stage}"
PREFIX="${LATTICE_PREFIX:-/usr}"

if (($# == 0)); then
  printf 'Usage: %s PROGRAM [ARG ...]\n' "${0##*/}" >&2
  exit 2
fi
if [[ "$STAGE_ROOT" != /* ]]; then
  STAGE_ROOT="$ROOT_DIR/$STAGE_ROOT"
fi

printf '==> Updating component repositories\n'
git -C "$ROOT_DIR" submodule update --remote --merge

printf '==> Rebuilding and refreshing the staged prefix\n'
"$ROOT_DIR/scripts/workspace.sh" stage

STAGED_PREFIX="$STAGE_ROOT/${PREFIX#/}"
if [[ ! -d "$STAGED_PREFIX" ]]; then
  printf 'error: workspace staging did not produce its prefix: %s\n' \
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
