#!/usr/bin/env bash

staged_daemon_keys=(settingsd notificationsd storaged networkd wallpaperd pluginsd filechooser)
declare -A staged_daemon_bus_names=(
  [settingsd]='org.plainroot.Settingsd'
  [notificationsd]='org.freedesktop.Notifications org.plainroot.Notifications'
  [storaged]='org.plainroot.Storaged'
  [networkd]='org.plainroot.Networkd'
  [pluginsd]='org.plainroot.Plugins'
  [filechooser]='org.freedesktop.impl.portal.desktop.plainroot'
)

known_staged_daemon() {
  local key
  for key in "${staged_daemon_keys[@]}"; do
    [[ "$1" != "$key" ]] || return 0
  done
  printf 'error: unknown staged daemon: %s\n' "$1" >&2
  printf 'Available daemons: %s\n' "${staged_daemon_keys[*]}" >&2
  return 2
}

set_staged_daemon_selection() {
  local selection=$1 key
  local -a keys
  selected_staged_daemons=()
  case "$selection" in
    all) keys=("${staged_daemon_keys[@]}") ;;
    none) return 0 ;;
    *)
      if [[ ! "$selection" =~ ^[a-z]+(,[a-z]+)*$ ]]; then
        printf 'error: use all, none, or a comma-separated daemon list: %s\n' "$selection" >&2
        return 2
      fi
      IFS=, read -r -a keys <<< "$selection"
      ;;
  esac
  for key in "${keys[@]}"; do
    known_staged_daemon "$key" || return 2
    selected_staged_daemons[$key]=1
  done
}

export_staged_daemon_selection() {
  local key
  local -a enabled=()
  for key in "${staged_daemon_keys[@]}"; do
    if [[ "${selected_staged_daemons[$key]:-0}" == 1 ]]; then
      enabled+=("$key")
    fi
  done
  local IFS=,
  export PLAINROOT_STAGED_DAEMONS="${enabled[*]:-none}"
}

staged_daemon_enabled() {
  local selection=${PLAINROOT_STAGED_DAEMONS:-all}
  [[ "$selection" == all || ",$selection," == *",$1,"* ]]
}

write_disabled_staged_activations() {
  local directory=$1 key name
  mkdir -p -- "$directory"
  for key in "${staged_daemon_keys[@]}"; do
    if staged_daemon_enabled "$key"; then
      continue
    fi
    local -a names
    read -r -a names <<< "${staged_daemon_bus_names[$key]:-}"
    for name in "${names[@]}"; do
      # Shadow installed descriptors so activation cannot launch a disabled daemon.
      printf '[D-BUS Service]\nName=%s\nExec=/bin/false\n' "$name" > "$directory/$name.service"
    done
  done
}
