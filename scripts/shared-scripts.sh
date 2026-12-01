#!/usr/bin/env bash

# This bootstrap belongs to the consumer so it can diagnose a missing checkout.
plainroot_shared_scripts_root() {
  local project_root=$1
  local scripts_root=${PLAINROOT_SCRIPTS_ROOT:-$project_root/plainroot-scripts}
  [[ "$scripts_root" == /* ]] || scripts_root="$project_root/$scripts_root"
  printf '%s\n' "$scripts_root"
}

plainroot_shared_script() {
  local project_root=$1 path=$2 scripts_root
  scripts_root="$(plainroot_shared_scripts_root "$project_root")"
  if [[ ! -r "$scripts_root/$path" ]]; then
    printf 'error: shared script %s is missing under %s\n' "$path" "$scripts_root" >&2
    printf 'Run git submodule update --init plainroot-scripts from the project root or set PLAINROOT_SCRIPTS_ROOT.\n' >&2
    return 1
  fi
  printf '%s/%s\n' "$scripts_root" "$path"
}
