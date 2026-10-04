#!/usr/bin/env bash
set -Eeuo pipefail

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
HYPRLAND_BIN="${HYPRLAND_BIN:-Hyprland}"
WALLPAPERD_BIN="${LATTICE_WALLPAPERD_BIN:-$ROOT_DIR/build/lattice-wallpaperd/lattice-wallpaperd}"
APPEARANCE_BIN="${LATTICE_APPEARANCE_BIN:-$ROOT_DIR/build/lattice-appearance/lattice-appearance}"
CONFIG_HOME="${XDG_CONFIG_HOME:-${HOME:?HOME must be set}/.config}"
WALLPAPERD_CONFIG="${LATTICE_WALLPAPERD_CONFIG:-$CONFIG_HOME/lattice-wallpaperd/01-calm-coast.lua}"
if [[ "$WALLPAPERD_CONFIG" != /* ]]; then
  WALLPAPERD_CONFIG="$ROOT_DIR/$WALLPAPERD_CONFIG"
fi

if [[ "$HYPRLAND_BIN" != */* ]]; then
  if ! HYPRLAND_BIN="$(command -v "$HYPRLAND_BIN")"; then
    printf 'error: Hyprland executable not found; set HYPRLAND_BIN\n' >&2
    exit 1
  fi
elif [[ ! -x "$HYPRLAND_BIN" ]]; then
  printf 'error: Hyprland executable is not executable: %s\n' "$HYPRLAND_BIN" >&2
  exit 1
fi

if [[ ! -x "$WALLPAPERD_BIN" ]]; then
  printf 'error: build-tree wallpaperd not found: %s\nRun `just build` first.\n' \
    "$WALLPAPERD_BIN" >&2
  exit 1
fi
if [[ ! -x "$APPEARANCE_BIN" ]]; then
  printf 'error: build-tree lattice-appearance not found: %s\nRun `just build` first.\n' \
    "$APPEARANCE_BIN" >&2
  exit 1
fi
if ! command -v wezterm >/dev/null 2>&1; then
  printf 'error: wezterm is required for the debug session\n' >&2
  exit 1
fi
if [[ ! -f "$WALLPAPERD_CONFIG" ]]; then
  printf 'error: wallpaperd config not found: %s\nSet LATTICE_WALLPAPERD_CONFIG to override it.\n' \
    "$WALLPAPERD_CONFIG" >&2
  exit 1
fi

export LATTICE_WALLPAPERD_BIN="$WALLPAPERD_BIN"
export LATTICE_APPEARANCE_BIN="$APPEARANCE_BIN"
export LATTICE_WALLPAPERD_CONFIG="$WALLPAPERD_CONFIG"
export LATTICE_WALLPAPERD_INSTANCE_ID="lattice-debug"

printf 'Starting debug Hyprland: %s\n' "$HYPRLAND_BIN"
printf 'Hyprland config: %s/config/hyprland-debug.lua\n' "$ROOT_DIR"
printf 'Wallpaper config: %s\n' "$WALLPAPERD_CONFIG"
printf 'Use a spare TTY for a separate compositor session.\n'

if "$HYPRLAND_BIN" --config "$ROOT_DIR/config/hyprland-debug.lua"; then
  session_status=0
else
  session_status=$?
fi

"$WALLPAPERD_BIN" --stop >/dev/null 2>&1 || true
exit "$session_status"
