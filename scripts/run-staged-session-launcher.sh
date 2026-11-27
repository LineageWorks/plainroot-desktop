#!/usr/bin/env bash
set -Eeuo pipefail

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
if (($# == 0)); then
  printf 'Usage: %s PROGRAM [ARG ...]\n' "${0##*/}" >&2
  exit 2
fi
source "$ROOT_DIR/scripts/staged-program.sh"
source "$ROOT_DIR/scripts/session-daemons.sh"
session_daemon_selection=${PLAINROOT_STAGED_DAEMONS:-all}
prepare_staged_program "$ROOT_DIR" "$@"
app=("${staged_command[@]}")

if [[ -z "${XDG_RUNTIME_DIR:-}" || ! -d "$XDG_RUNTIME_DIR" || \
      ! -w "$XDG_RUNTIME_DIR" ]]; then
  printf 'error: a writable XDG_RUNTIME_DIR is required for staged sessions\n' >&2
  exit 1
fi
if [[ "$(stat -c '%u' -- "$XDG_RUNTIME_DIR")" != "$UID" ]]; then
  printf 'error: XDG_RUNTIME_DIR is not owned by the current user: %s\n' \
    "$XDG_RUNTIME_DIR" >&2
  exit 1
fi
if ! command -v flock >/dev/null 2>&1; then
  printf 'error: flock is required to manage staged sessions safely\n' >&2
  exit 1
fi

control_dir="$XDG_RUNTIME_DIR/plainroot-staged-session"
lock_file="$control_dir/lock"
pid_file="$control_dir/launcher.pid"
environment_file="$control_dir/attach.env"
if [[ -L "$control_dir" ]]; then
  printf 'error: staged-session control path must not be a symlink: %s\n' \
    "$control_dir" >&2
  exit 1
fi
mkdir -m 700 -p -- "$control_dir"
if [[ "$(stat -c '%u' -- "$control_dir")" != "$UID" ]]; then
  printf 'error: staged-session control path is not owned by the current user: %s\n' \
    "$control_dir" >&2
  exit 1
fi
chmod 700 -- "$control_dir"
exec 9>"$lock_file"
chmod 600 -- "$lock_file"
if ! flock -n 9; then
  old_pid="$(cat -- "$pid_file" 2>/dev/null || true)"
  if [[ "$old_pid" =~ ^[1-9][0-9]*$ ]]; then
    printf 'error: a staged session is already running (PID %s)\n' \
      "$old_pid" >&2
  else
    printf 'error: another staged session is starting\n' >&2
  fi
  exit 1
fi
rm -f -- "$environment_file"
printf '%s\n' "$BASHPID" > "$pid_file"
chmod 600 "$pid_file"

session_root=""
cleanup_session() {
  # A stop request can arrive while dbus-run-session is already exiting.
  trap '' INT TERM
  rm -f -- "$environment_file" "$pid_file"
  if [[ -n "$session_root" ]]; then
    rm -rf -- "$session_root"
  fi
}
trap cleanup_session EXIT
trap 'exit 143' TERM
trap 'exit 130' INT

settingsd_bin="$PLAINROOT_STAGED_PREFIX/bin/plainroot-settingsd"
if session_daemon_enabled settingsd && [[ ! -x "$settingsd_bin" ]]; then
  printf 'error: staged settingsd is missing: %s\nRun just stage first.\n' \
    "$settingsd_bin" >&2
  exit 1
fi

session_root="$(mktemp -d "$XDG_RUNTIME_DIR/pr.XXXXXX")"
chmod 700 "$session_root"

export XDG_CONFIG_HOME="$session_root/config"
export XDG_DATA_HOME="$session_root/data"
export XDG_CACHE_HOME="$session_root/cache"
export XDG_STATE_HOME="$session_root/state"

notificationsd_bin="$PLAINROOT_STAGED_PREFIX/bin/plainroot-notificationsd"
if session_daemon_enabled notificationsd && [[ -x "$notificationsd_bin" ]]; then
  notifications_mode=
  if ! session_has_wayland; then
    notifications_mode=' --no-display'
  fi
  mkdir -p "$XDG_DATA_HOME/dbus-1/services"
  cat > "$XDG_DATA_HOME/dbus-1/services/org.freedesktop.Notifications.service" <<EOF
[D-BUS Service]
Name=org.freedesktop.Notifications
Exec="$notificationsd_bin" --run$notifications_mode
EOF
fi

if [[ "${PLAINROOT_STAGED_FILECHOOSER:-0}" == "1" ]]; then
  staged_filechooser="$PLAINROOT_STAGED_PREFIX/libexec/plainroot-filechooser-portal"
  portal_broker=/usr/libexec/xdg-desktop-portal
  gtk_portal_descriptor=/usr/share/xdg-desktop-portal/portals/gtk.portal
  if [[ ! -x "$staged_filechooser" ]]; then
    printf 'error: staged Plainroot FileChooser backend is missing: %s\n' \
      "$staged_filechooser" >&2
    exit 1
  fi
  if [[ ! -x "$portal_broker" || ! -f "$gtk_portal_descriptor" ]]; then
    printf 'error: staged FileChooser testing requires xdg-desktop-portal and its GTK backend\n' \
      >&2
    exit 1
  fi

  check_staged_libraries "$staged_filechooser"

  # Keep this opt-in portal routing entirely inside the temporary private
  # session. The normal staged session must not alter the host portal choice.
  mkdir -p "$session_root/data/dbus-1/services" \
    "$session_root/share/dbus-1/services" \
    "$session_root/share/xdg-desktop-portal/portals"
  cat > "$session_root/data/dbus-1/services/org.freedesktop.portal.Desktop.service" <<EOF
[D-BUS Service]
Name=org.freedesktop.portal.Desktop
Exec=$portal_broker --verbose
EOF
  cat > "$session_root/share/dbus-1/services/org.freedesktop.impl.portal.desktop.plainroot.service" <<EOF
[D-BUS Service]
Name=org.freedesktop.impl.portal.desktop.plainroot
Exec=$staged_filechooser
EOF
  cp "$ROOT_DIR/plainroot-filechooser/data/plainroot.portal" \
    "$session_root/share/xdg-desktop-portal/portals/plainroot.portal"
  cat > "$session_root/share/xdg-desktop-portal/plainrootde-portals.conf" <<'EOF'
[preferred]
default=hyprland;gtk
org.freedesktop.impl.portal.FileChooser=plainroot;gtk
EOF
  portal_data_dirs="${XDG_DATA_DIRS:-/usr/local/share:/usr/share}"
  case ":$portal_data_dirs:" in
    *:/usr/share:*) ;;
    *) portal_data_dirs="$portal_data_dirs:/usr/share" ;;
  esac
  export XDG_DATA_DIRS="$session_root/share:$portal_data_dirs"
  export XDG_CURRENT_DESKTOP=PlainrootDE:Hyprland
  export PLAINROOT_FILECHOOSER_TRACE=1
  printf 'Staged Plainroot FileChooser portal is enabled for this private session.\n'
fi

write_disabled_session_activations "$session_root/disabled-services"

cat > "$session_root/dbus-session.conf" <<EOF
<busconfig>
  <type>session</type>
  <listen>unix:dir=$session_root</listen>
  <auth>EXTERNAL</auth>
  <!-- Permit normal D-Bus activation inside this private session bus. -->
  <servicedir>$session_root/disabled-services</servicedir>
  <standard_session_servicedirs/>
  <policy context="default">
    <allow send_destination="*" eavesdrop="true"/>
    <allow eavesdrop="true"/>
    <allow own="*"/>
  </policy>
</busconfig>
EOF

printf 'Starting staged session from %s\n' "$PLAINROOT_STAGED_PREFIX"
printf 'Selected staged daemons: %s\n' "${PLAINROOT_STAGED_DAEMONS:-all}"
printf 'Temporary session data: %s (removed on exit)\n' "$session_root"
dbus-run-session --config-file="$session_root/dbus-session.conf" -- \
  "$ROOT_DIR/scripts/run-staged-session-child.sh" \
  "$session_root" "$environment_file" "$BASHPID" "${app[@]}" 9>&-
