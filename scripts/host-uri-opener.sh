#!/usr/bin/env bash

host_uri_environment=(
  PATH LD_LIBRARY_PATH
  DBUS_SESSION_BUS_ADDRESS
  DISPLAY WAYLAND_DISPLAY XAUTHORITY
  XDG_RUNTIME_DIR XDG_CONFIG_HOME XDG_DATA_HOME XDG_CACHE_HOME XDG_STATE_HOME
  XDG_CONFIG_DIRS XDG_DATA_DIRS XDG_CURRENT_DESKTOP XDG_SESSION_DESKTOP DESKTOP_SESSION
  GSETTINGS_BACKEND GSETTINGS_SCHEMA_DIR
  HYPRLAND_INSTANCE_SIGNATURE
)

capture_host_uri_opener() {
  # A staged command inside a debug session already has the outer host opener.
  if [[ -n "${PLAINROOT_HOST_URI_OPENER:-}" ]]; then
    return 0
  fi
  local gio name saved
  gio=$(type -P gio) || return 0
  if [[ "$gio" != /* ]]; then gio="$PWD/$gio"; fi
  for name in "${host_uri_environment[@]}"; do
    saved="PLAINROOT_HOST_URI_$name"
    if [[ -v "$name" ]]; then
      export "$saved=${!name}"
    else
      unset "$saved"
    fi
  done
  export PLAINROOT_HOST_URI_GIO="$gio"
  export PLAINROOT_HOST_URI_OPENER="${BASH_SOURCE[0]}"
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  if (( $# != 1 )); then
    exit 2
  fi
  case "${1,,}" in
    http://*|https://*) ;;
    *) exit 2 ;;
  esac

  # Connections and activation tokens from the nested compositor cannot be
  # reused with the host compositor.
  unset_args=(-u WAYLAND_SOCKET -u XDG_ACTIVATION_TOKEN -u DESKTOP_STARTUP_ID
              -u PLAINROOT_HOST_URI_OPENER -u PLAINROOT_HOST_URI_GIO)
  host_values=()
  for name in "${host_uri_environment[@]}"; do
    saved="PLAINROOT_HOST_URI_$name"
    unset_args+=(-u "$saved")
    if [[ -v "$saved" ]]; then
      host_values+=("$name=${!saved}")
    else
      unset_args+=(-u "$name")
    fi
  done
  exec /usr/bin/env "${unset_args[@]}" "${host_values[@]}" \
    "${PLAINROOT_HOST_URI_GIO:?}" open "$1"
fi
