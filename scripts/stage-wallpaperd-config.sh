#!/usr/bin/env bash
set -Eeuo pipefail

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
BUILD_ROOT="${PLAINROOT_BUILD_ROOT:-$ROOT_DIR/build}"
STAGE_ROOT="${1:-$ROOT_DIR/.stage}"
if [[ "$BUILD_ROOT" != /* ]]; then
  BUILD_ROOT="$ROOT_DIR/$BUILD_ROOT"
fi
if [[ "$STAGE_ROOT" != /* ]]; then
  STAGE_ROOT="$ROOT_DIR/$STAGE_ROOT"
fi

SOURCE_CONFIG="$ROOT_DIR/config/wallpaperd-config.lua"
PLUGIN_PATH="$BUILD_ROOT/plainroot-wallpaperd/libplainroot-sound-visualizer.so"
TARGET_CONFIG="$STAGE_ROOT/etc/plainroot/wallpaperd-config.lua"

if [[ ! -f "$PLUGIN_PATH" ]]; then
  printf 'error: workspace visualizer plugin is missing: %s\nRun just build first.\n' \
    "$PLUGIN_PATH" >&2
  exit 1
fi

mkdir -p -- "$(dirname -- "$TARGET_CONFIG")"
temporary_config="$TARGET_CONFIG.tmp.$$"
trap 'rm -f -- "$temporary_config"' EXIT

escaped_plugin_path="${PLUGIN_PATH//\\/\\\\}"
escaped_plugin_path="${escaped_plugin_path//&/\\&}"
escaped_plugin_path="${escaped_plugin_path//|/\\|}"
sed -e "s|path = \"\.\./build/plainroot-wallpaperd/libplainroot-sound-visualizer\.so\"|path = \"$escaped_plugin_path\"|" \
  "$SOURCE_CONFIG" > "$temporary_config"
if ! rg -Fq "path = \"$PLUGIN_PATH\"" "$temporary_config"; then
  printf 'error: unable to resolve the visualizer plugin path in %s\n' \
    "$SOURCE_CONFIG" >&2
  exit 1
fi

chmod 0644 "$temporary_config"
mv -f -- "$temporary_config" "$TARGET_CONFIG"
trap - EXIT
printf '==> Staged wallpaperd config: %s\n' "$TARGET_CONFIG"
