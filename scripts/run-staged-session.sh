#!/usr/bin/env bash
set -Eeuo pipefail

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"

source "$ROOT_DIR/scripts/staged-session-daemon-options.sh"

usage() {
  cat <<EOF
Usage: ${0##*/} [OPTIONS] [--] PROGRAM [ARG ...]

  --daemons LIST          Replace the startup list with all, none, or comma-separated names.
  --enable-daemon NAME    Add one daemon to the startup list.
  --disable-daemon NAME   Remove one daemon from the startup list.
  --help                  Show this help.

Available daemons: ${staged_daemon_keys[*]}
The default is all. Set PLAINROOT_STAGED_DAEMONS to choose a starting list.
EOF
}

declare -A selected_staged_daemons
set_staged_daemon_selection "${PLAINROOT_STAGED_DAEMONS-all}"
while (($#)); do
  case "$1" in
    --help|-h) usage; exit 0 ;;
    --) shift; break ;;
    --daemons|--enable-daemon|--disable-daemon)
      if (($# < 2)); then
        printf 'error: %s requires an argument\n' "$1" >&2
        exit 2
      fi
      option=$1
      value=$2
      shift 2
      ;;
    --daemons=*|--enable-daemon=*|--disable-daemon=*)
      option=${1%%=*}
      value=${1#*=}
      shift
      ;;
    -*)
      printf 'error: unknown staged-session option: %s\n' "$1" >&2
      usage >&2
      exit 2
      ;;
    *) break ;;
  esac

  case "$option" in
    --daemons) set_staged_daemon_selection "$value" ;;
    --enable-daemon|--disable-daemon)
      known_staged_daemon "$value"
      if [[ "$option" == --enable-daemon ]]; then
        selected_staged_daemons[$value]=1
      else
        selected_staged_daemons[$value]=0
      fi
      ;;
  esac
done

if (($# == 0)); then
  usage >&2
  exit 2
fi

export_staged_daemon_selection
if [[ "${PLAINROOT_STAGED_FILECHOOSER:-0}" == 1 ]] && ! staged_daemon_enabled filechooser; then
  printf 'error: staged FileChooser routing requires the filechooser daemon to be enabled\n' >&2
  exit 2
fi

for command_name in dbus-run-session gdbus; do
  if ! command -v "$command_name" >/dev/null 2>&1; then
    printf 'error: %s is required for a staged session\n' "$command_name" >&2
    exit 1
  fi
done

# Let run-staged prepare the workspace and stage, then run a private-bus
# wrapper with the exact staged library/resource environment it creates.
exec "$ROOT_DIR/scripts/run-staged.sh" "$(command -v bash)" \
  "$ROOT_DIR/scripts/run-staged-session-launcher.sh" "$@"
