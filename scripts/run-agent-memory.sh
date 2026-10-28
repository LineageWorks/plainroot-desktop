#!/usr/bin/env bash
set -Eeuo pipefail

DESKTOP_ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
MEMORY_ROOT="${PLAINROOT_AGENT_MEMORY_ROOT:-$DESKTOP_ROOT/../plainroot-agent-memory}"
MEMORY_ROOT="$(cd -- "$MEMORY_ROOT" 2>/dev/null && pwd -P)" || {
  printf 'error: Plainroot Agent Memory checkout not found: %s\n' \
    "${PLAINROOT_AGENT_MEMORY_ROOT:-$DESKTOP_ROOT/../plainroot-agent-memory}" >&2
  exit 2
}

CLIENT="$MEMORY_ROOT/builddir/plainroot-memory"
RUNNER="$MEMORY_ROOT/scripts/run.sh"

if [[ ! -x "$CLIENT" ]]; then
  printf 'error: plainroot-memory client is not built: %s\n' "$CLIENT" >&2
  printf 'Build it from the independent checkout with: cd %s && just build\n' \
    "$MEMORY_ROOT" >&2
  exit 127
fi

if [[ ! -x "$RUNNER" ]]; then
  printf 'error: Agent Memory runtime helper is missing: %s\n' "$RUNNER" >&2
  exit 2
fi

exec "$RUNNER" "$CLIENT" "$@"
