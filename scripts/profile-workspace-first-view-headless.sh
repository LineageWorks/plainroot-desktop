#!/usr/bin/env bash
set -euo pipefail

fixture=$1
runs=$2
open_mode=$3
profile_dir=$4

output_dir="$profile_dir"
if [[ -z "$output_dir" ]]; then
  output_dir="$HOME/plainroot-debug-data/large-document-first-view-headless-$(date -u +%Y%m%dT%H%M%SZ)"
fi
PLAINROOT_FIRST_VIEW_OPEN_MODE="$open_mode" \
  ./scripts/run-staged.sh ./scripts/headless-session.sh -- \
  ./plainroot-editor/scripts/profile-large-document-first-view.sh \
  "$fixture" "$runs" "$output_dir"
