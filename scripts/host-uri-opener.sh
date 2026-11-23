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

in_staged_session() {
  [[ -n "${PLAINROOT_STAGED_PREFIX:-}" &&
     -n "${DBUS_SESSION_BUS_ADDRESS:-}" &&
     -n "${XDG_RUNTIME_DIR:-}" &&
     "${XDG_DATA_HOME:-}" == "$XDG_RUNTIME_DIR"/pr.??????/data ]]
}

run_staged_firefox() {
  local firefox host_data profile url
  local -a urls=()
  if ! firefox="$(command -v firefox)"; then
    printf 'error: Firefox is required for the staged browser\n' >&2
    exit 1
  fi

  host_data="${PLAINROOT_HOST_URI_XDG_DATA_HOME:-$HOME/.local/share}"
  profile="${PLAINROOT_FIREFOX_DEV_PROFILE:-$host_data/plainroot/firefox-dev}"
  mkdir -p -m 700 -- "$profile" || exit 1
  profile="$(realpath -- "$profile")" || exit 1

  for url in "$@"; do
    urls+=(--url "$url")
  done
  exec "$firefox" --profile "$profile" "${urls[@]}"
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  if (( $# != 1 )); then
    exit 2
  fi
  case "${1,,}" in
    http://*|https://*) ;;
    *) exit 2 ;;
  esac

  if in_staged_session; then
    run_staged_firefox "$1"
  fi
  if [[ -z "${PLAINROOT_HOST_URI_GIO:-}" ]]; then
    printf 'plainroot: could not find the host browser environment\n' >&2
    exit 1
  fi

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
