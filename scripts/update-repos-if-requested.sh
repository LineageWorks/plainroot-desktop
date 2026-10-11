#!/usr/bin/env bash
set -Eeuo pipefail

if [[ "${PLAINROOT_UPDATE_REPOS:-0}" != "1" ]]; then
  exit 0
fi

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
printf '==> Updating component repositories (PLAINROOT_UPDATE_REPOS=1)\n'
git -C "$ROOT_DIR" submodule update --remote --merge
