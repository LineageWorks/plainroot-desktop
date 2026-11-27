#!/usr/bin/env bash
set -Eeuo pipefail

root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
source "$root/scripts/shared-scripts.sh"
launcher="$(plainroot_shared_script "$root" bin/run-localized)"
exec "$launcher" "$@"
