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

capture_existing_staged_host() {
  local runtime="${XDG_RUNTIME_DIR:-}" data="${XDG_DATA_HOME:-}"
  local pid entry name saved value first
  local -a launcher
  # A shell opened before the opener was added can recover the host context
  # that the staged launcher inherited before it started the private bus.
  [[ -n "$runtime" && "$data" == "$runtime"/pr.??????/data ]] || return 1
  read -r pid < "$runtime/plainroot-staged-session/launcher.pid" || return 1
  [[ "$pid" =~ ^[1-9][0-9]*$ && -O "/proc/$pid" ]] || return 1
  mapfile -d '' -t launcher < "/proc/$pid/cmdline" || return 1
  [[ "${launcher[1]:-}" == */scripts/run-staged-session-launcher.sh ]] || return 1
  for name in "${host_uri_environment[@]}"; do
    unset "PLAINROOT_HOST_URI_$name"
  done
  while IFS= read -r -d '' entry; do
    name="${entry%%=*}"
    for saved in "${host_uri_environment[@]}"; do
      [[ "$name" == "$saved" ]] || continue
      value="${entry#*=}"
      first="${value%%:*}"
      # Strip the staged prefix that run-staged.sh prepended to these paths.
      case "$name" in
        PATH|LD_LIBRARY_PATH|XDG_CONFIG_DIRS|XDG_DATA_DIRS)
          while [[ "$first" == "${PLAINROOT_STAGED_PREFIX:?}"/* ]]; do
            if [[ "$value" != *:* ]]; then break 2; fi
            value="${value#*:}"
            first="${value%%:*}"
          done
          ;;
        GSETTINGS_SCHEMA_DIR)
          if [[ "$value" == "${PLAINROOT_STAGED_PREFIX:?}"/* ]]; then break; fi
          ;;
      esac
      export "PLAINROOT_HOST_URI_$name=$value"
      break
    done
  done < "/proc/$pid/environ" || return 1
  [[ -n "${PLAINROOT_HOST_URI_DBUS_SESSION_BUS_ADDRESS:-}" &&
     "$PLAINROOT_HOST_URI_DBUS_SESSION_BUS_ADDRESS" != "${DBUS_SESSION_BUS_ADDRESS:-}" ]] || return 1
  PLAINROOT_HOST_URI_GIO=gio
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  if (( $# != 1 )); then
    exit 2
  fi
  case "${1,,}" in
    http://*|https://*) ;;
    *) exit 2 ;;
  esac

  if [[ -z "${PLAINROOT_HOST_URI_GIO:-}" ]] && ! capture_existing_staged_host; then
    printf 'plainroot: could not find the staged session’s host browser environment\n' >&2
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
