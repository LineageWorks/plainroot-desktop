#!/usr/bin/env bash

source "$ROOT_DIR/scripts/workspace-paths.sh"
source "$ROOT_DIR/scripts/staged-program.sh"

print_session_preflight_options() {
  cat <<'USAGE'
  --plan [--json]       Describe preparation and runtime without starting anything.
  --existing-only       Reuse existing artifacts or fail. Never build, stage, or update repos.
USAGE
}

resolve_session_preparation() {
  local kind=$1 rebuild=${PLAINROOT_REBUILD:-1} stage=${PLAINROOT_STAGE:-1}
  local repos=${PLAINROOT_UPDATE_REPOS:-0}
  build_root="$(workspace_build_root "$ROOT_DIR")"
  build_action=reuse stage_action=unused repo_action=none missing_project= stage_prefix=
  if [[ ! "$rebuild" =~ ^[01]$ || ! "$stage" =~ ^[01]$ ]]; then
    printf 'error: PLAINROOT_REBUILD and PLAINROOT_STAGE must be 0 or 1\n' >&2
    return 2
  fi

  if [[ "$kind" != workspace ]]; then
    stage_root=${PLAINROOT_STAGE_ROOT:-$ROOT_DIR/.stage}
    [[ "$stage_root" == /* ]] || stage_root="$ROOT_DIR/$stage_root"
    stage_root="$(realpath -m -- "$stage_root")"
    stage_prefix="$stage_root/${PLAINROOT_PREFIX:-/usr}"
    stage_prefix="$(realpath -ms -- "$stage_prefix")"
    if [[ "$kind" == inherited ]]; then
      stage_prefix=${PLAINROOT_STAGED_PREFIX:-}
    elif [[ "$stage" == 1 && "$session_existing_only" == 0 ]]; then
      stage_action=refresh
    fi
    if [[ "$stage_action" != refresh ]]; then
      if [[ -d "$stage_prefix" ]]; then stage_action=reuse; else stage_action=missing; fi
    fi
  fi

  if [[ "$kind" == inherited || ( "$kind" == staged && "$session_existing_only" == 1 ) ]]; then
    build_action=unused
    return 0
  fi
  if [[ "$kind" == workspace && "$prepare_workspace" == 0 ]]; then
    build_action=external
    return 0
  fi
  if [[ "$session_existing_only" == 0 && "$repos" == 1 ]]; then repo_action=update; fi
  if [[ "$session_existing_only" == 0 && "$rebuild" == 1 ]]; then
    build_action=build
  elif ! missing_project="$(workspace_first_unconfigured_project "$build_root")"; then
    if [[ "$session_existing_only" == 1 ]]; then build_action=missing; else build_action=build; fi
  fi
}

enforce_session_preparation() {
  if [[ "$build_action" == missing ]]; then
    local missing_path=$missing_project
    [[ "$missing_path" == /* ]] || missing_path="$build_root/$missing_project"
    printf 'error: existing build is incomplete: %s\n' "$missing_path" >&2
    return 1
  fi
  if [[ "$stage_action" == missing ]]; then
    printf 'error: staged prefix is missing: %s\n' "${stage_prefix:-run just stage first}" >&2
    return 1
  fi
}

session_command_path() {
  local program=${1:-}
  [[ -n "$program" ]] || return 0
  case "$program" in
    /*) printf '%s\n' "$program" ;;
    */*) printf '%s\n' "$ROOT_DIR/${program#./}" ;;
    *) type -P -- "$program" || printf '%s\n' "$program" ;;
  esac
}

session_plan() {
  local kind=$1 selection=$2 program=$3 compositor=$4
  shift 4
  python3 "$ROOT_DIR/scripts/session-result.py" plan "$session_json" "$kind" \
    "$build_root" "$build_action" "$missing_project" "$stage_prefix" "$stage_action" \
    "$repo_action" "$selection" "$session_required_daemons" "$program" "$compositor" "$@"
}

validate_session_output_options() {
  if ((session_json && !session_plan_only)); then
    printf 'error: --json requires --plan\n' >&2
    return 2
  fi
}
