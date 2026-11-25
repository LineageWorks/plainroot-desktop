#!/usr/bin/env bash
set -Eeuo pipefail

action=$1
monitor=$2
if [[ ! "$monitor" =~ ^[[:alnum:]_.:-]+$ ]]; then
  printf 'error: invalid Wayland output name: %s\n' "$monitor" >&2
  exit 2
fi

output_dir="$HOME/plainroot-debug-data"
case "$action" in
  screenshot)
    delay_seconds=$3
    if [[ ! "$delay_seconds" =~ ^[0-9]{1,9}([.][0-9]{1,3})?$ ]]; then
      printf 'error: delay must be seconds, optionally with up to three decimal places\n' >&2
      exit 2
    fi
    sleep "$delay_seconds"
    mkdir -p -- "$output_dir"
    exec grim -o "$monitor" "$output_dir/screenshot-$monitor-$(date +%Y%m%d-%H%M%S).png"
    ;;
  record)
    mkdir -p -- "$output_dir"
    exec wf-recorder -o "$monitor" -f "$output_dir/recording-$monitor-$(date +%Y%m%d-%H%M%S).mp4"
    ;;
  *) printf 'error: unknown capture action: %s\n' "$action" >&2; exit 2 ;;
esac
