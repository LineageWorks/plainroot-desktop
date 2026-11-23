#!/usr/bin/env bash
set -Eeuo pipefail

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
BUILD_ROOT="${PLAINROOT_BUILD_ROOT:-$ROOT_DIR/build}"
STAGE_ROOT="${PLAINROOT_STAGE_ROOT:-$ROOT_DIR/.stage}"
PREFIX="${PLAINROOT_PREFIX:-/usr}"
BUILD_TYPE="${PLAINROOT_BUILD_TYPE:-debugoptimized}"
MD4C_SOURCE_DIR="$ROOT_DIR/third_party/md4c"
MCU_SOURCE_DIR="$ROOT_DIR/third_party/material-color-utilities"

PROJECTS=(
  plainroot-core
  plainroot-net
  plainroot-storage
  plainroot-storaged
  plainroot-i18n
  plainroot-config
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
  plainroot-settingsd
  plainroot-state
  plainroot-validation
  plainroot-ui
  plainroot-ui-mdviewer
  plainroot-toolkit
  plainroot-filechooser
  plainroot-wallpaperd
  plainroot-plugins
  plainroot-notifications
  plainroot-panel
  plainroot-about
  plainroot-appearance
  plainroot-cli
  plainroot-calculator
  plainroot-editor
  plainroot-rss
  plainroot-billiards
  plainroot-system-monitor
)

usage() {
  printf 'Usage: %s {build|build-if-needed|build-audio-visualizer-test|test|stage|stage-only}\n' "${0##*/}"
}

if (($# != 1)); then
  usage >&2
  exit 2
fi

ACTION="$1"
case "$ACTION" in
  build|build-if-needed|build-audio-visualizer-test|test|stage|stage-only) ;;
  *) usage >&2; exit 2 ;;
esac

PLAINROOT_REBUILD="${PLAINROOT_REBUILD:-1}"
if [[ "$PLAINROOT_REBUILD" != "0" && "$PLAINROOT_REBUILD" != "1" ]]; then
  printf 'error: PLAINROOT_REBUILD must be 0 or 1\n' >&2
  exit 2
fi

if [[ "$BUILD_ROOT" != /* ]]; then
  BUILD_ROOT="$ROOT_DIR/$BUILD_ROOT"
fi
if [[ "$STAGE_ROOT" != /* ]]; then
  STAGE_ROOT="$ROOT_DIR/$STAGE_ROOT"
fi

for path in "$BUILD_ROOT" "$STAGE_ROOT"; do
  if [[ "$path" == / || -z "$path" ]]; then
    printf 'error: refusing unsafe build/stage path: %s\n' "$path" >&2
    exit 2
  fi
done

if ! command -v meson >/dev/null 2>&1; then
  printf 'error: Meson is required but was not found in PATH\n' >&2
  exit 1
fi

if [[ -n "${PLAINROOT_BUILD_JOBS:-}" ]]; then
  JOBS="$PLAINROOT_BUILD_JOBS"
else
  JOBS="$(getconf _NPROCESSORS_ONLN 2>/dev/null || printf '2')"
fi
if [[ ! "$JOBS" =~ ^[1-9][0-9]*$ ]]; then
  printf 'error: PLAINROOT_BUILD_JOBS must be a positive integer\n' >&2
  exit 2
fi

LOCAL_PKGCONFIG_PATH=""
for project in "${PROJECTS[@]}"; do
  pc_dir="$BUILD_ROOT/$project/meson-uninstalled"
  LOCAL_PKGCONFIG_PATH+="${LOCAL_PKGCONFIG_PATH:+:}$pc_dir"
done
# Keep caller-provided pkg-config paths out of workspace builds. Meson still
# searches its platform paths for system dependencies, after these build-tree
# package directories.
export PKG_CONFIG_PATH="$LOCAL_PKGCONFIG_PATH"

configure_and_build() {
  local project="$1"
  local project_dir="$ROOT_DIR/$project"
  local build_dir="$BUILD_ROOT/$project"
  local meson_args=(
    --prefix "$PREFIX"
    --buildtype "$BUILD_TYPE"
    --pkg-config-path "$LOCAL_PKGCONFIG_PATH"
  )
  local -a local_dependencies=()
  local dependency

  if [[ ! -f "$project_dir/meson.build" ]]; then
    printf 'error: missing Meson project: %s\n' "$project_dir" >&2
    exit 1
  fi
  mapfile -t local_dependencies < <(
    sed -nE "s/.*dependency\\(['\"](plainroot-[[:alnum:]-]+)['\"].*/\\1/p" \
      "$project_dir/meson.build" | sort -u
  )
  for dependency in "${local_dependencies[@]}"; do
    local workspace_project="$dependency"
    if [[ "$dependency" == plainroot-toolkit-lua ]]; then
      workspace_project=plainroot-toolkit
    elif [[ "$dependency" == plainroot-toolkit-graph-view ]]; then
      workspace_project=plainroot-toolkit
    elif [[ "$dependency" == plainroot-storage-client ]]; then
      workspace_project=plainroot-storage
    elif [[ "$dependency" == plainroot-storage-network-client ]]; then
      workspace_project=plainroot-storage
    elif [[ "$dependency" == plainroot-appearance-operations ]]; then
      workspace_project=plainroot-appearance
    elif [[ "$dependency" == plainroot-plugins-client ]]; then
      workspace_project=plainroot-plugins
    fi
    local pc_file="$BUILD_ROOT/$workspace_project/meson-uninstalled/$dependency-uninstalled.pc"
    if [[ ! -f "$pc_file" ]]; then
      printf 'error: %s requires %s from the workspace build, but its uninstalled package is missing: %s\n' \
        "$project" "$dependency" "$pc_file" >&2
      exit 1
    fi
  done
  if [[ "$project" == plainroot-ui-mdviewer ]]; then
    meson_args+=("-Dmd4c_source_dir=$MD4C_SOURCE_DIR")
  elif [[ "$project" == plainroot-appearance ]]; then
    if [[ ! -f "$MCU_SOURCE_DIR/LICENSE" ]]; then
      printf 'error: Material Color Utilities source is missing: %s\n' "$MCU_SOURCE_DIR" >&2
      printf 'Initialize it with: git submodule update --init third_party/material-color-utilities\n' >&2
      exit 1
    fi
    meson_args+=("-Dmaterial_color_utilities_source_dir=$MCU_SOURCE_DIR")
  elif [[ "$project" == plainroot-cli ]]; then
    meson_args+=(-Dappearance_cli=enabled)
  elif [[ "$project" == plainroot-toolkit ]]; then
    meson_args+=(-Dbuild_showcase=true)
  elif [[ "$project" == plainroot-filechooser ]]; then
    local portal_registration="${PLAINROOT_FILECHOOSER_PORTAL_REGISTRATION:-true}"
    if [[ "$portal_registration" != true && "$portal_registration" != false ]]; then
      printf 'error: PLAINROOT_FILECHOOSER_PORTAL_REGISTRATION must be true or false\n' >&2
      exit 2
    fi
    meson_args+=("-Dportal_registration=$portal_registration")
  fi

  printf '\n==> Configure and build %s\n' "$project"
  if [[ -f "$build_dir/meson-private/coredata.dat" ]]; then
    if [[ -f "$build_dir/build.ninja" ]]; then
      meson configure "$build_dir" --clearcache "${meson_args[@]}"
    else
      # Meson's coredata can remain after generated backend files are removed.
      # Reconfigure the existing tree to recreate build.ninja before compiling.
      meson setup --reconfigure "$build_dir" "$project_dir" "${meson_args[@]}"
    fi
  else
    meson setup "$build_dir" "$project_dir" "${meson_args[@]}"
  fi
  meson compile -C "$build_dir" -j "$JOBS"

  if ((${#local_dependencies[@]})); then
    local dependency_info expected_build_dir
    dependency_info="$(meson introspect --dependencies "$build_dir")"
    for dependency in "${local_dependencies[@]}"; do
      local workspace_project="$dependency"
      if [[ "$dependency" == plainroot-toolkit-lua ]]; then
        workspace_project=plainroot-toolkit
      elif [[ "$dependency" == plainroot-toolkit-graph-view ]]; then
        workspace_project=plainroot-toolkit
      elif [[ "$dependency" == plainroot-storage-client ]]; then
        workspace_project=plainroot-storage
      elif [[ "$dependency" == plainroot-storage-network-client ]]; then
        workspace_project=plainroot-storage
      elif [[ "$dependency" == plainroot-appearance-operations ]]; then
        workspace_project=plainroot-appearance
      fi
      expected_build_dir="$(cd -- "$BUILD_ROOT/$workspace_project" && pwd -P)"
      if ! grep -Fq "$expected_build_dir/" <<<"$dependency_info"; then
        printf 'error: %s did not resolve %s from its workspace build directory: %s\n' \
          "$project" "$dependency" "$expected_build_dir" >&2
        exit 1
      fi
    done
  fi
}

configure_and_build_audio_visualizer_test() {
  local project='plainroot-audio-visualizer-test'
  local project_dir="$ROOT_DIR/plainroot-audio-visualizer/examples/audio-visualizer-test"
  local build_dir="$BUILD_ROOT/$project"
  local meson_args=(
    --prefix "$PREFIX"
    --buildtype "$BUILD_TYPE"
    --pkg-config-path "$LOCAL_PKGCONFIG_PATH"
  )
  local dependency dependency_info expected_build_dir

  if [[ ! -f "$project_dir/meson.build" ]]; then
    printf 'error: missing audio visualizer test app: %s\n' "$project_dir" >&2
    exit 1
  fi
  for dependency in plainroot-audio plainroot-audio-visualizer plainroot-toolkit plainroot-ui; do
    local pc_file="$BUILD_ROOT/$dependency/meson-uninstalled/$dependency-uninstalled.pc"
    if [[ ! -f "$pc_file" ]]; then
      printf 'error: %s requires the workspace build of %s; missing %s\n' \
        "$project" "$dependency" "$pc_file" >&2
      exit 1
    fi
  done

  printf '\n==> Configure and build %s\n' "$project"
  if [[ -f "$build_dir/meson-private/coredata.dat" ]]; then
    if [[ -f "$build_dir/build.ninja" ]]; then
      meson configure "$build_dir" --clearcache "${meson_args[@]}"
    else
      meson setup --reconfigure "$build_dir" "$project_dir" "${meson_args[@]}"
    fi
  else
    meson setup "$build_dir" "$project_dir" "${meson_args[@]}"
  fi
  meson compile -C "$build_dir" -j "$JOBS"

  dependency_info="$(meson introspect --dependencies "$build_dir")"
  for dependency in plainroot-audio plainroot-audio-visualizer plainroot-toolkit plainroot-ui; do
    expected_build_dir="$(cd -- "$BUILD_ROOT/$dependency" && pwd -P)"
    if ! grep -Fq "$expected_build_dir/" <<<"$dependency_info"; then
      printf 'error: %s did not resolve %s from its workspace build directory: %s\n' \
        "$project" "$dependency" "$expected_build_dir" >&2
      exit 1
    fi
  done
}

configure_and_test_validation_state_integration() {
  local project='plainroot-validation-state-integration'
  local project_dir="$ROOT_DIR/plainroot-validation/examples/state-integration"
  local build_dir="$BUILD_ROOT/$project"
  local workspace_library_path="${1:?workspace library path is required}"
  local meson_args=(
    --prefix "$PREFIX"
    --buildtype "$BUILD_TYPE"
    --pkg-config-path "$LOCAL_PKGCONFIG_PATH"
  )
  local dependency pc_file dependency_info expected_build_dir

  for dependency in plainroot-state plainroot-validation; do
    pc_file="$BUILD_ROOT/$dependency/meson-uninstalled/$dependency-uninstalled.pc"
    if [[ ! -f "$pc_file" ]]; then
      printf 'error: validation state integration requires the workspace build of %s; missing %s\n' \
        "$dependency" "$pc_file" >&2
      exit 1
    fi
  done

  printf '\n==> Configure and build %s\n' "$project"
  if [[ -f "$build_dir/meson-private/coredata.dat" ]]; then
    if [[ -f "$build_dir/build.ninja" ]]; then
      meson configure "$build_dir" --clearcache "${meson_args[@]}"
    else
      meson setup --reconfigure "$build_dir" "$project_dir" "${meson_args[@]}"
    fi
  else
    meson setup "$build_dir" "$project_dir" "${meson_args[@]}"
  fi
  meson compile -C "$build_dir" -j "$JOBS"

  dependency_info="$(meson introspect --dependencies "$build_dir")"
  for dependency in plainroot-state plainroot-validation; do
    expected_build_dir="$(cd -- "$BUILD_ROOT/$dependency" && pwd -P)"
    if ! grep -Fq "$expected_build_dir/" <<<"$dependency_info"; then
      printf 'error: %s did not resolve %s from its workspace build directory: %s\n' \
        "$project" "$dependency" "$expected_build_dir" >&2
      exit 1
    fi
  done

  printf '\n==> Test %s\n' "$project"
  env LD_LIBRARY_PATH="$workspace_library_path" \
    meson test -C "$build_dir" --print-errorlogs
}

build_all() {
  for project in "${PROJECTS[@]}"; do
    configure_and_build "$project"
  done
}

test_all() {
  if [[ "$PLAINROOT_REBUILD" == "1" ]] || ! build_tree_exists; then
    build_all
  else
    printf '\n==> Reusing existing workspace build (PLAINROOT_REBUILD=0)\n'
  fi
  local WORKSPACE_LIBRARY_PATH=""
  local library_directory
  for library_directory in "$BUILD_ROOT"/*; do
    [[ -f "$library_directory/meson-private/coredata.dat" ]] || continue
    WORKSPACE_LIBRARY_PATH+="${WORKSPACE_LIBRARY_PATH:+:}$library_directory"
  done
  if [[ -z "$WORKSPACE_LIBRARY_PATH" ]]; then
    printf 'error: no configured workspace library directories were found\n' >&2
    exit 1
  fi
  for project in "${PROJECTS[@]}"; do
    printf '\n==> Test %s\n' "$project"
    env LD_LIBRARY_PATH="$WORKSPACE_LIBRARY_PATH" \
      meson test -C "$BUILD_ROOT/$project" --print-errorlogs
  done
  configure_and_test_validation_state_integration "$WORKSPACE_LIBRARY_PATH"
  "$ROOT_DIR/scripts/check-no-gio-runtime.sh" "$BUILD_ROOT" "$STAGE_ROOT"
}

stage_outputs() {
  for project in "${PROJECTS[@]}"; do
    if [[ "$project" == plainroot-billiards ]]; then
      printf '\n==> Excluding %s from the default desktop stage\n' "$project"
      continue
    fi
    printf '\n==> Stage %s under %s\n' "$project" "$STAGE_ROOT"
    meson install -C "$BUILD_ROOT/$project" --no-rebuild \
      --destdir "$STAGE_ROOT"
  done
}

stage_all() {
  if [[ "$PLAINROOT_REBUILD" == "1" ]] || ! build_tree_exists; then
    build_all
  else
    printf '\n==> Reusing existing workspace build (PLAINROOT_REBUILD=0)\n'
  fi
  stage_outputs
}

build_tree_exists() {
  local project
  for project in "${PROJECTS[@]}"; do
    if [[ ! -f "$BUILD_ROOT/$project/meson-private/coredata.dat" ||
          ! -f "$BUILD_ROOT/$project/build.ninja" ]]; then
      printf '==> Build tree is incomplete: %s needs Meson setup\n' "$project"
      return 1
    fi
  done
}

printf 'Workspace: %s\nBuild tree: %s\nPrefix: %s\n' \
  "$ROOT_DIR" "$BUILD_ROOT" "$PREFIX"
printf 'Parallel jobs: %s\n' "$JOBS"

case "$ACTION" in
  build) build_all ;;
  build-if-needed)
    if [[ "$PLAINROOT_REBUILD" == "1" ]] || ! build_tree_exists; then
      build_all
    else
      printf '\n==> Reusing existing workspace build (PLAINROOT_REBUILD=0)\n'
    fi
    ;;
  build-audio-visualizer-test) configure_and_build_audio_visualizer_test ;;
  test) test_all ;;
  stage) stage_all ;;
  stage-only) stage_outputs ;;
esac
