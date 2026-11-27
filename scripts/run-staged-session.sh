#!/usr/bin/env bash
set -Eeuo pipefail

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"

source "$ROOT_DIR/scripts/session-daemon-options.sh"
source "$ROOT_DIR/scripts/session-preflight.sh"
source "$ROOT_DIR/scripts/session-artifacts.sh"
session_plan_only=0 session_json=0 session_existing_only=0

usage() {
  printf 'Usage: %s [OPTIONS] [--] PROGRAM [ARG ...]\n' "${0##*/}"
  print_session_preflight_options
  print_session_daemon_options
  printf 'The default is all. Set PLAINROOT_STAGED_DAEMONS to choose a starting list.\n'
}

declare -A selected_session_daemons
set_session_daemon_selection "${PLAINROOT_STAGED_DAEMONS-all}"
while (($#)); do
  case "$1" in
    --help|-h) usage; exit 0 ;;
    --) shift; break ;;
    --plan) session_plan_only=1; shift ;;
    --json) session_json=1; shift ;;
    --existing-only) session_existing_only=1; shift ;;
    --daemons|--daemons=*|--enable-daemon|--enable-daemon=*|--disable-daemon|--disable-daemon=*|--require-daemon|--require-daemon=*)
      apply_session_daemon_option "$@"
      shift "$session_daemon_option_args"
      ;;
    -*)
      printf 'error: unknown staged-session option: %s\n' "$1" >&2
      usage >&2
      exit 2
      ;;
    *) break ;;
  esac

done

if (($# == 0)); then
  usage >&2
  exit 2
fi

export_session_daemon_selection PLAINROOT_STAGED_DAEMONS
session_daemon_selection=$PLAINROOT_STAGED_DAEMONS
export_required_session_daemons
validate_session_output_options
if [[ "${PLAINROOT_STAGED_FILECHOOSER:-0}" == 1 ]] && ! session_daemon_enabled filechooser; then
  printf 'error: staged FileChooser routing requires the filechooser daemon to be enabled\n' >&2
  exit 2
fi

resolve_session_preparation staged
if ((session_plan_only)); then
  program="$(resolve_staged_program "$ROOT_DIR" "$1" "$stage_prefix")" || program="$1"
  session_plan staged "$session_daemon_selection" "$program" "" display inherited
  exit
fi
enforce_session_preparation

for command_name in dbus-run-session flock gdbus python3; do
  if ! command -v "$command_name" >/dev/null 2>&1; then
    printf 'error: %s is required for a staged session\n' "$command_name" >&2
    exit 1
  fi
done

# Let run-staged prepare the workspace and stage, then run a private-bus
# wrapper with the exact staged library/resource environment it creates.
PLAINROOT_SESSION_EXISTING_ONLY=$session_existing_only \
  exec "$ROOT_DIR/scripts/run-staged.sh" "$(command -v bash)" \
    "$ROOT_DIR/scripts/run-staged-session-launcher.sh" "$@"
