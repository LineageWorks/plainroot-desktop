#!/usr/bin/env bash
set -Eeuo pipefail

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"

if (($# == 0)); then
  printf 'Usage: %s PROGRAM [ARG ...]\n' "${0##*/}" >&2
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
