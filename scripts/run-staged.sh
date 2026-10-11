#!/usr/bin/env bash
set -Eeuo pipefail

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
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

"$ROOT_DIR/scripts/update-repos-if-requested.sh"

printf '==> Preparing the workspace build\n'
"$ROOT_DIR/scripts/workspace.sh" build-if-needed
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
                 "$STAGED_PREFIX"/lib/*-linux-gnu; do
  [[ -d "$directory" ]] && library_paths+=("$directory")
done
staged_library_path="$(IFS=:; printf '%s' "${library_paths[*]}")"

export PATH="$STAGED_PREFIX/bin:$PATH"
export LD_LIBRARY_PATH="${staged_library_path}${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
export XDG_DATA_DIRS="$STAGED_PREFIX/share:${XDG_DATA_DIRS:-/usr/local/share:/usr/share}"
export XDG_CONFIG_DIRS="$STAGED_PREFIX/etc/xdg:${XDG_CONFIG_DIRS:-/etc/xdg}"
export PLAINROOT_I18N_LOCALE_DIR="${PLAINROOT_I18N_LOCALE_DIR:-$STAGED_PREFIX/share/locale}"
export PLAINROOT_GFX_VULKAN_SHADER_DIR="${PLAINROOT_GFX_VULKAN_SHADER_DIR:-$STAGED_PREFIX/share/plainroot-gfx-vulkan/shaders}"
if [[ -d "$STAGED_PREFIX/share/glib-2.0/schemas" ]]; then
  export GSETTINGS_SCHEMA_DIR="$STAGED_PREFIX/share/glib-2.0/schemas"
fi

if [[ "$1" != /* ]]; then
  if [[ "$1" == */* ]]; then
    set -- "$ROOT_DIR/$1" "${@:2}"
  elif executable="$(type -P -- "$1")"; then
    set -- "$executable" "${@:2}"
  else
    printf 'error: program is not on the staged or host PATH: %s\n' "$1" >&2
    exit 127
  fi
fi

if [[ "${1##*/}" == "plainroot-wallpaperd" ]]; then
  has_run=false
  has_config=false
  for argument in "$@"; do
    case "$argument" in
      --run) has_run=true ;;
      --config) has_config=true ;;
    esac
  done

  if [[ "$has_run" == true && "$has_config" == false ]]; then
    wallpaperd_config="${PLAINROOT_WALLPAPERD_CONFIG:-$STAGE_ROOT/etc/plainroot/wallpaperd-config.lua}"
    if [[ "$wallpaperd_config" != /* ]]; then
      wallpaperd_config="$ROOT_DIR/$wallpaperd_config"
    fi
    if [[ ! -f "$wallpaperd_config" ]]; then
      printf 'error: staged wallpaperd config is missing: %s\nRun just stage first.\n' \
        "$wallpaperd_config" >&2
      exit 1
    fi
    printf '==> Using wallpaperd config: %s\n' "$wallpaperd_config"
    set -- "$@" --config "$wallpaperd_config"
  fi
elif [[ "${1##*/}" == "plainroot-panel" ]]; then
  has_config=false
  for argument in "$@"; do
    case "$argument" in
      --config) has_config=true ;;
    esac
  done

  if [[ "$has_config" == false ]]; then
    panel_config="${PLAINROOT_PANEL_CONFIG:-$STAGE_ROOT/etc/plainroot/panels.lua}"
    if [[ "$panel_config" != /* ]]; then
      panel_config="$ROOT_DIR/$panel_config"
    fi
    if [[ ! -f "$panel_config" ]]; then
      printf 'error: staged panel config is missing: %s\nRun just stage first.\n' \
        "$panel_config" >&2
      exit 1
    fi
    printf '==> Using panel config: %s\n' "$panel_config"
    set -- "$@" --config "$panel_config"
  fi
fi

exec "$@"
