#!/usr/bin/env bash
set -Eeuo pipefail

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
source "$ROOT_DIR/scripts/host-uri-opener.sh"
source "$ROOT_DIR/scripts/staged-program.sh"
source "$ROOT_DIR/scripts/shared-scripts.sh"
capture_host_uri_opener
STAGE_ROOT="${PLAINROOT_STAGE_ROOT:-$ROOT_DIR/.stage}"
PREFIX="${PLAINROOT_PREFIX:-/usr}"
PLAINROOT_STAGE="${PLAINROOT_STAGE:-1}"

if (($# == 0)); then
  printf 'Usage: %s PROGRAM [ARG ...]\n' "${0##*/}" >&2
  exit 2
fi
if [[ "$PLAINROOT_STAGE" != "0" && "$PLAINROOT_STAGE" != "1" ]]; then
  printf 'error: PLAINROOT_STAGE must be 0 or 1\n' >&2
  exit 2
fi
if [[ "$STAGE_ROOT" != /* ]]; then
  STAGE_ROOT="$ROOT_DIR/$STAGE_ROOT"
fi
STAGE_ROOT="$(realpath -m -- "$STAGE_ROOT")"

if [[ "${PLAINROOT_SESSION_EXISTING_ONLY:-0}" == 1 ]]; then
  PLAINROOT_STAGE=0
  unset PLAINROOT_SESSION_EXISTING_ONLY
else
  update_repos="$(plainroot_shared_script "$ROOT_DIR" bin/update-repos-if-requested)"
  "$update_repos" "$ROOT_DIR"
  printf '==> Preparing the workspace build\n'
  "$ROOT_DIR/scripts/workspace.sh" build-if-needed
fi
if [[ "$PLAINROOT_STAGE" == "1" ]]; then
  printf '==> Refreshing the staged prefix\n'
  "$ROOT_DIR/scripts/workspace.sh" stage-only
else
  printf '==> Reusing the existing staged prefix (PLAINROOT_STAGE=0)\n'
fi

STAGED_PREFIX="$STAGE_ROOT/${PREFIX#/}"
if [[ ! -d "$STAGED_PREFIX" ]]; then
  printf 'error: staged prefix is missing: %s\n' \
    "$STAGED_PREFIX" >&2
  exit 1
fi
export PLAINROOT_STAGED_PREFIX="$STAGED_PREFIX"
export PLAINROOT_STAGE_ROOT="$STAGE_ROOT"

library_paths=()
for directory in "$STAGED_PREFIX/lib" "$STAGED_PREFIX/lib64" \
                 "$STAGED_PREFIX"/lib/*-linux-gnu*; do
  [[ -d "$directory" ]] && library_paths+=("$directory")
done
staged_library_path="$(IFS=:; printf '%s' "${library_paths[*]}")"

export PATH="$STAGED_PREFIX/bin:$PATH"
export LD_LIBRARY_PATH="$staged_library_path"
export XDG_DATA_DIRS="$STAGED_PREFIX/share:${XDG_DATA_DIRS:-/usr/local/share:/usr/share}"
export XDG_CONFIG_DIRS="$STAGED_PREFIX/etc/xdg:${XDG_CONFIG_DIRS:-/etc/xdg}"
export PLAINROOT_I18N_LOCALE_DIR="${PLAINROOT_I18N_LOCALE_DIR:-$STAGED_PREFIX/share/locale}"
export PLAINROOT_GFX_VULKAN_SHADER_DIR="${PLAINROOT_GFX_VULKAN_SHADER_DIR:-$STAGED_PREFIX/share/plainroot-gfx-vulkan/shaders}"
if [[ -d "$STAGED_PREFIX/share/glib-2.0/schemas" ]]; then
  export GSETTINGS_SCHEMA_DIR="$STAGED_PREFIX/share/glib-2.0/schemas"
fi

prepare_staged_program "$ROOT_DIR" "$@"
exec "${staged_command[@]}"
