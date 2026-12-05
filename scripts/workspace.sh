#!/usr/bin/env bash
set -Eeuo pipefail

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
source "$ROOT_DIR/scripts/workspace-paths.sh"
BUILD_ROOT="$(workspace_build_root "$ROOT_DIR")"
STAGE_ROOT="${PLAINROOT_STAGE_ROOT:-$ROOT_DIR/.stage}"
PREFIX="${PLAINROOT_PREFIX:-/usr}"
BUILD_TYPE="${PLAINROOT_BUILD_TYPE:-debugoptimized}"
BUILD_TESTS="${PLAINROOT_BUILD_TESTS:-false}"
PLAINROOT_REBUILD="${PLAINROOT_REBUILD:-1}"

usage() {
  printf 'Usage: %s {build|build-if-needed|build-project PROJECT|test|stage|stage-only}\n' "${0##*/}"
}

if (($# < 1 || $# > 2)); then usage >&2; exit 2; fi
ACTION=$1
PROJECT_ARG=${2:-}
case "$ACTION" in
  build|build-if-needed|test|stage|stage-only) (($# == 1)) || { usage >&2; exit 2; } ;;
  build-project) (($# == 2)) || { usage >&2; exit 2; } ;;
  *) usage >&2; exit 2 ;;
esac
[[ "$PLAINROOT_REBUILD" == 0 || "$PLAINROOT_REBUILD" == 1 ]] || {
  printf 'error: PLAINROOT_REBUILD must be 0 or 1\n' >&2; exit 2;
}
[[ "$BUILD_TESTS" == true || "$BUILD_TESTS" == false ]] || {
  printf 'error: PLAINROOT_BUILD_TESTS must be true or false\n' >&2; exit 2;
}
[[ "$ACTION" != test ]] || BUILD_TESTS=true

JOBS="${PLAINROOT_BUILD_JOBS:-$(getconf _NPROCESSORS_ONLN 2>/dev/null || printf '2')}"
[[ "$JOBS" =~ ^[1-9][0-9]*$ ]] || {
  printf 'error: PLAINROOT_BUILD_JOBS must be a positive integer\n' >&2; exit 2;
}
[[ "$STAGE_ROOT" == /* ]] || STAGE_ROOT="$ROOT_DIR/$STAGE_ROOT"
[[ -n "$STAGE_ROOT" && "$STAGE_ROOT" != / ]] || {
  printf 'error: refusing unsafe stage root: %s\n' "$STAGE_ROOT" >&2; exit 2;
}

if [[ "$ACTION" == build-project ]]; then
  case " ${PROJECTS[*]} " in *" $PROJECT_ARG "*) ;; *) printf 'error: unknown Desktop project: %s\n' "$PROJECT_ARG" >&2; exit 2 ;; esac
fi

LOCAL_PKGCONFIG_PATH=""
for project in "${API_PROJECTS[@]}"; do
  LOCAL_PKGCONFIG_PATH+="${LOCAL_PKGCONFIG_PATH:+:}$API_BUILD_ROOT/$project/meson-uninstalled"
done
for project in "${PROJECTS[@]}"; do
  LOCAL_PKGCONFIG_PATH+="${LOCAL_PKGCONFIG_PATH:+:}$BUILD_ROOT/$project/meson-uninstalled"
done
export PKG_CONFIG_PATH="$LOCAL_PKGCONFIG_PATH"

workspace_dependency_project() {
  case "$1" in
    plainroot-source) printf '%s\n' plainroot-core ;;
    plainroot-toolkit-lua|plainroot-toolkit-lua-canvas|plainroot-toolkit-graph-view|plainroot-toolkit-file-preview) printf '%s\n' plainroot-toolkit ;;
    plainroot-storage-client|plainroot-storage-network-client) printf '%s\n' plainroot-storage ;;
    plainroot-appearance-operations) printf '%s\n' plainroot-appearance ;;
    plainroot-plugins-client|plainroot-plugins-media) printf '%s\n' plainroot-plugins ;;
    plainroot-notifications-ui) printf '%s\n' plainroot-notifications ;;
    *) printf '%s\n' "$1" ;;
  esac
}

has_build_tests_option() {
  local options_file=$1/meson.options
  [[ -f "$options_file" ]] || options_file=$1/meson_options.txt
  [[ -f "$options_file" ]] && grep -q "^option('build_tests'," "$options_file"
}

ensure_api_build() {
  [[ -x "$API_ROOT/scripts/workspace.sh" ]] || {
    printf 'error: plainroot-api workspace is missing: %s\n' "$API_ROOT" >&2; exit 1;
  }
  printf '\n==> Prepare API dependencies from %s\n' "$API_ROOT"
  PLAINROOT_SCRIPTS_ROOT="$(plainroot_shared_scripts_root "$ROOT_DIR")" \
    PLAINROOT_BUILD_ROOT="$API_BUILD_ROOT" \
    PLAINROOT_BUILD_TESTS=false \
    "$API_ROOT/scripts/workspace.sh" build-if-needed
}

configure_and_build() {
  local project=$1 project_dir="$ROOT_DIR/$1" build_dir="$BUILD_ROOT/$1"
  local dependency workspace_project package_path dependency_info expected_build_dir
  local -a dependencies=() meson_args=(--prefix "$PREFIX" --buildtype "$BUILD_TYPE" --pkg-config-path "$LOCAL_PKGCONFIG_PATH")

  [[ -f "$project_dir/meson.build" ]] || {
    printf 'error: missing Meson project: %s\n' "$project_dir" >&2; exit 1;
  }
  mapfile -t dependencies < <(sed -nE "s/.*dependency\\(['\"](plainroot-[[:alnum:]-]+)['\"].*/\\1/p" "$project_dir/meson.build" | sort -u)
  for dependency in "${dependencies[@]}"; do
    workspace_project="$(workspace_dependency_project "$dependency")"
    package_path="$API_BUILD_ROOT/$workspace_project/meson-uninstalled/$dependency-uninstalled.pc"
    if [[ ! -f "$package_path" ]]; then
      package_path="$BUILD_ROOT/$workspace_project/meson-uninstalled/$dependency-uninstalled.pc"
    fi
    [[ -f "$package_path" ]] || {
      printf 'error: %s requires %s, but the workspace package is missing: %s\n' "$project" "$dependency" "$package_path" >&2
      exit 1
    }
  done

  case "$project" in
    plainroot-appearance)
      local mcu_source_dir="$ROOT_DIR/third_party/material-color-utilities"
      [[ -f "$mcu_source_dir/LICENSE" ]] || {
        printf 'error: Material Color Utilities source is missing: %s\n' "$mcu_source_dir" >&2; exit 1;
      }
      meson_args+=("-Dmaterial_color_utilities_source_dir=$mcu_source_dir") ;;
    plainroot-cli) meson_args+=(-Dappearance_cli=enabled -Dauth_cli=enabled) ;;
    plainroot-filechooser)
      local portal_registration="${PLAINROOT_FILECHOOSER_PORTAL_REGISTRATION:-true}"
      [[ "$portal_registration" == true || "$portal_registration" == false ]] || {
        printf 'error: PLAINROOT_FILECHOOSER_PORTAL_REGISTRATION must be true or false\n' >&2; exit 2;
      }
      meson_args+=("-Dportal_registration=$portal_registration") ;;
  esac
  if has_build_tests_option "$project_dir"; then meson_args+=("-Dbuild_tests=$BUILD_TESTS"); fi

  printf '\n==> Configure and build %s\n' "$project"
  plainroot_meson_configure "$project_dir" "$build_dir" "${meson_args[@]}"
  meson compile -C "$build_dir" -j "$JOBS"

  if ((${#dependencies[@]})); then
    dependency_info="$(meson introspect --dependencies "$build_dir")"
    for dependency in "${dependencies[@]}"; do
      workspace_project="$(workspace_dependency_project "$dependency")"
      if [[ -d "$API_BUILD_ROOT/$workspace_project" ]]; then
        expected_build_dir="$API_BUILD_ROOT/$workspace_project"
      else
        expected_build_dir="$BUILD_ROOT/$workspace_project"
      fi
      expected_build_dir="$(cd -- "$expected_build_dir" && pwd -P)"
      grep -Fq "$expected_build_dir/" <<<"$dependency_info" || {
        printf 'error: %s did not resolve %s from the expected build %s\n' "$project" "$dependency" "$expected_build_dir" >&2
        exit 1
      }
    done
  fi
}

build_all() {
  ensure_api_build
  for project in "${PROJECTS[@]}"; do configure_and_build "$project"; done
}

build_tree_exists() {
  local project
  if ! project="$(workspace_first_unconfigured_project "$BUILD_ROOT")"; then
    printf '==> Desktop build tree is incomplete: %s needs Meson setup\n' "$project"
    return 1
  fi
}

prepare_build() {
  ensure_api_build
  if [[ "$PLAINROOT_REBUILD" == 1 ]] || ! build_tree_exists; then
    for project in "${PROJECTS[@]}"; do configure_and_build "$project"; done
  else
    printf '==> Reusing existing Desktop build (PLAINROOT_REBUILD=0)\n'
  fi
}

test_all() {
  prepare_build
  local library_path project status=0
  local -a summary=()
  library_path="$(workspace_library_path "$BUILD_ROOT")"
  for project in "${PROJECTS[@]}"; do
    printf '\n==> Test %s\n' "$project"
    if env LD_LIBRARY_PATH="$library_path" meson test --no-rebuild -C "$BUILD_ROOT/$project" --print-errorlogs; then
      summary+=("passed  $project  ($BUILD_ROOT/$project/meson-logs)")
    else
      status=1
      summary+=("failed  $project  ($BUILD_ROOT/$project/meson-logs)")
    fi
  done
  if "$ROOT_DIR/scripts/check-runtime-dependencies.sh" "$BUILD_ROOT" "$STAGE_ROOT"; then
    summary+=("passed  runtime dependency audit")
  else
    status=1
    summary+=("failed  runtime dependency audit")
  fi
  printf '\n==> Test summary\n%s\n' "${summary[@]}"
  return "$status"
}

source "$ROOT_DIR/scripts/stage-workspace.sh"

stage_all() {
  prepare_build
  stage_outputs
}

printf 'Desktop root: %s\nBuild tree: %s\nAPI root: %s\nPrefix: %s\n' "$ROOT_DIR" "$BUILD_ROOT" "$API_ROOT" "$PREFIX"
printf 'Parallel jobs: %s\n' "${PLAINROOT_BUILD_JOBS:-$(getconf _NPROCESSORS_ONLN 2>/dev/null || printf '2')}"
case "$ACTION" in
  build) build_all ;;
  build-if-needed) prepare_build ;;
  build-project)
    ensure_api_build
    configure_and_build "$PROJECT_ARG" ;;
  test) test_all ;;
  stage) stage_all ;;
  stage-only) stage_outputs ;;
esac
