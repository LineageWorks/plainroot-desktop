#!/usr/bin/env bash

session_daemon_keys=(settingsd notificationsd storaged networkd wallpaperd pluginsd filechooser)
declare -A session_daemon_bus_names=(
  [settingsd]='org.plainroot.Settingsd'
  [notificationsd]='org.freedesktop.Notifications org.plainroot.Notifications'
  [storaged]='org.plainroot.Storaged'
  [networkd]='org.plainroot.Networkd'
  [pluginsd]='org.plainroot.Plugins'
  [filechooser]='org.freedesktop.impl.portal.desktop.plainroot'
)

known_session_daemon() {
  local key
  for key in "${session_daemon_keys[@]}"; do
    [[ "$1" != "$key" ]] || return 0
  done
  printf 'error: unknown session daemon: %s\n' "$1" >&2
  printf 'Available daemons: %s\n' "${session_daemon_keys[*]}" >&2
  return 2
}

set_session_daemon_selection() {
  local selection=$1 key
  local -a keys
  selected_session_daemons=()
  case "$selection" in
    all) keys=("${session_daemon_keys[@]}") ;;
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
    known_session_daemon "$key" || return 2
    selected_session_daemons[$key]=1
  done
}

export_session_daemon_selection() {
  local variable=$1 key
  local -a enabled=()
  for key in "${session_daemon_keys[@]}"; do
    if [[ "${selected_session_daemons[$key]:-0}" == 1 ]]; then
      enabled+=("$key")
    fi
  done
  local IFS=,
  printf -v "$variable" '%s' "${enabled[*]:-none}"
  export "$variable"
}

session_daemon_enabled() {
  local selection=${session_daemon_selection:-all}
  [[ "$selection" == all || ",$selection," == *",$1,"* ]]
}

print_session_daemon_options() {
  cat <<EOF
  --daemons LIST          Replace the startup list with all, none, or comma-separated names.
  --enable-daemon NAME    Add one daemon to the startup list.
  --disable-daemon NAME   Remove one daemon from the startup list.
  --require-daemon NAME  Require readiness and include this daemon in the startup list.
  --help                  Show session options.
Available daemons: ${session_daemon_keys[*]}
EOF
}

apply_session_daemon_option() {
  local option=${1%%=*} value
  if [[ "$1" == *=* ]]; then
    value=${1#*=}
    session_daemon_option_args=1
  elif (($# >= 2)); then
    value=$2
    session_daemon_option_args=2
  else
    printf 'error: %s requires an argument\n' "$option" >&2
    return 2
  fi

  case "$option" in
    --daemons) set_session_daemon_selection "$value" ;;
    --require-daemon)
      known_session_daemon "$value" || return 2
      selected_session_daemons[$value]=1
      session_required_daemons+=",${value}"
      ;;
    --enable-daemon|--disable-daemon)
      known_session_daemon "$value" || return 2
      if [[ "$option" == --enable-daemon ]]; then
        selected_session_daemons[$value]=1
      else
        selected_session_daemons[$value]=0
      fi
      ;;
  esac
}

session_required_daemons=""
export_required_session_daemons() {
  local key
  local -a required=()
  for key in "${session_daemon_keys[@]}"; do
    if [[ "$session_required_daemons," == *",$key,"* ]]; then
      if ! session_daemon_enabled "$key"; then
        printf 'error: required daemon is disabled: %s\n' "$key" >&2
        return 2
      fi
      required+=("$key")
    fi
  done
  local IFS=,
  session_required_daemons="${required[*]:-none}"
  export PLAINROOT_SESSION_REQUIRED_DAEMONS="$session_required_daemons"
}

write_disabled_session_activations() {
  local directory=$1 key name
  mkdir -p -- "$directory"
  for key in "${session_daemon_keys[@]}"; do
    if session_daemon_enabled "$key"; then
      continue
    fi
    local -a names
    read -r -a names <<< "${session_daemon_bus_names[$key]:-}"
    for name in "${names[@]}"; do
      # Shadow installed descriptors so activation cannot launch a disabled daemon.
      printf '[D-BUS Service]\nName=%s\nExec=/bin/false\n' "$name" > "$directory/$name.service"
    done
  done
}
