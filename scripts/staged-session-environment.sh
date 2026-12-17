#!/usr/bin/env bash

source "$(dirname -- "${BASH_SOURCE[0]}")/host-uri-opener.sh"

# Share the session configuration without recording the launcher's full environment.
staged_session_variables=(
  DBUS_SESSION_BUS_ADDRESS PATH LD_LIBRARY_PATH
  LANG LANGUAGE LC_ALL LC_CTYPE LC_NUMERIC LC_TIME LC_COLLATE LC_MONETARY
  LC_MESSAGES LC_PAPER LC_NAME LC_ADDRESS LC_TELEPHONE LC_MEASUREMENT LC_IDENTIFICATION
  DISPLAY WAYLAND_DISPLAY XAUTHORITY HYPRLAND_INSTANCE_SIGNATURE
  XDG_CONFIG_HOME XDG_DATA_HOME XDG_CACHE_HOME XDG_STATE_HOME
  XDG_CONFIG_DIRS XDG_DATA_DIRS XDG_CURRENT_DESKTOP XDG_SESSION_DESKTOP DESKTOP_SESSION
  GSETTINGS_BACKEND GSETTINGS_SCHEMA_DIR
  PLAINROOT_STAGED_PREFIX PLAINROOT_STAGE_ROOT PLAINROOT_PANEL_CONFIG
  PLAINROOT_I18N_LOCALE_DIR PLAINROOT_GFX_VULKAN_SHADER_DIR
  PLAINROOT_STAGED_DAEMONS PLAINROOT_STAGED_FILECHOOSER PLAINROOT_FILECHOOSER_TRACE
  PLAINROOT_WALLPAPERD_INSTANCE_ID
  PLAINROOT_FIREFOX_DEV_PROFILE PLAINROOT_HOST_URI_OPENER PLAINROOT_HOST_URI_GIO
  "${host_uri_environment[@]/#/PLAINROOT_HOST_URI_}"
)

publish_staged_session_environment() (
  local session_root=$1 environment_file=$2 launcher_pid=$3 name
  local pending_file="$session_root/attach.env"
  umask 077
  {
    printf '%s\0' "$launcher_pid"
    for name in "${staged_session_variables[@]}"; do
      if [[ -v "$name" ]]; then
        printf '%s=%s\0' "$name" "${!name}"
      fi
    done
  } > "$pending_file"
  mv -T -- "$pending_file" "$environment_file"
)

restore_staged_session_environment() {
  local entry name
  local -A values=()
  for entry in "$@"; do
    name=${entry%%=*}
    [[ "$entry" == *=* && "$name" =~ ^[A-Z_][A-Z_0-9]*$ ]] || return 1
    values[$name]=${entry#*=}
  done
  for name in "${staged_session_variables[@]}"; do
    if [[ ${values[$name]+present} ]]; then
      export "$name=${values[$name]}"
    else
      unset "$name"
    fi
  done
}
