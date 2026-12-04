#!/usr/bin/env bash

workspace_scripts_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
ROOT_DIR="${workspace_scripts_dir%/*}"
source "$workspace_scripts_dir/shared-scripts.sh"
workspace_meson_lib="$(plainroot_shared_script "${workspace_scripts_dir%/*}" lib/meson.sh)" || return
source "$workspace_meson_lib"

# Projects owned by the Desktop root. Reusable APIs live in the sibling
# plainroot-api root and are built before these consumers.
PROJECTS=(
  plainroot-storaged
  plainroot-settingsd
  plainroot-filechooser
  plainroot-wallpaperd
  plainroot-plugins
  plainroot-notifications
  plainroot-panel
  plainroot-about
  plainroot-appearance
  plainroot-cli
  plainroot-system-monitor
)
# Include the independent launcher checkout when present.
if [[ -f "$ROOT_DIR/plainroot-launcher/meson.build" ]]; then
  PROJECTS+=(plainroot-launcher)
fi

API_ROOT="${PLAINROOT_API_ROOT:-$ROOT_DIR/../plainroot-api}"
[[ "$API_ROOT" == /* ]] || API_ROOT="$ROOT_DIR/$API_ROOT"
API_ROOT="$(realpath -m -- "$API_ROOT")"
API_BUILD_ROOT="${PLAINROOT_API_BUILD_ROOT:-$API_ROOT/build}"
[[ "$API_BUILD_ROOT" == /* ]] || API_BUILD_ROOT="$ROOT_DIR/$API_BUILD_ROOT"
API_BUILD_ROOT="$(realpath -m -- "$API_BUILD_ROOT")"
API_PROJECTS=(
  plainroot-core
  plainroot-net
  plainroot-auth
  plainroot-storage
  plainroot-config
  plainroot-i18n
  plainroot-audio
  plainroot-image
  plainroot-render
  plainroot-graph
  plainroot-graph-lua
  plainroot-system-info
  plainroot-audio-visualizer
  plainroot-canvas-lua
  plainroot-gfx-vulkan
  plainroot-wayland
  plainroot-settings-client
  plainroot-state
  plainroot-validation
  plainroot-ui
  plainroot-ui-mdviewer
  plainroot-toolkit
)
STAGE_PROJECTS=("${API_PROJECTS[@]}" "${PROJECTS[@]}")

workspace_build_root() {
  local workspace_root=$1
  local build_root=${PLAINROOT_BUILD_ROOT:-$workspace_root/build}
  [[ "$build_root" == /* ]] || build_root="$workspace_root/$build_root"
  realpath -m -- "$build_root"
}

workspace_library_path() {
  local build_root=$1 project
  local -a library_dirs=()
  for project in "${API_PROJECTS[@]}"; do
    if [[ -f "$API_BUILD_ROOT/$project/meson-private/coredata.dat" ]]; then
      library_dirs+=("$API_BUILD_ROOT/$project")
    fi
  done
  for project in "${PROJECTS[@]}"; do
    if [[ -f "$build_root/$project/meson-private/coredata.dat" ]]; then
      library_dirs+=("$build_root/$project")
    fi
  done
  local IFS=:
  printf '%s' "${library_dirs[*]}"
}

use_workspace_libraries() {
  local library_path
  library_path="$(workspace_library_path "$1")"
  export LD_LIBRARY_PATH="$library_path"
  # A stage-provided default would override lookup beside the build library.
  if [[ -n "${PLAINROOT_STAGED_PREFIX:-}" &&
        "${PLAINROOT_GFX_VULKAN_SHADER_DIR:-}" == "$PLAINROOT_STAGED_PREFIX/share/plainroot-gfx-vulkan/shaders" ]]; then
    unset PLAINROOT_GFX_VULKAN_SHADER_DIR
  fi
}

# Print the first project that needs setup, with failure status when incomplete.
workspace_first_unconfigured_project() {
  local project
  if ! project="$(plainroot_meson_first_unconfigured_project "$API_BUILD_ROOT" "${API_PROJECTS[@]}")"; then
    printf '%s/%s\n' "$API_BUILD_ROOT" "$project"
    return 1
  fi
  plainroot_meson_first_unconfigured_project "$1" "${PROJECTS[@]}"
}
