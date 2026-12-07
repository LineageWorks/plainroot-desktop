#!/usr/bin/env bash
set -Eeuo pipefail

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
source "$ROOT_DIR/scripts/session-daemon-options.sh"
source "$ROOT_DIR/scripts/session-preflight.sh"
source "$ROOT_DIR/scripts/session-artifacts.sh"
session_plan_only=0 session_json=0 session_existing_only=0
preparation=inherited
if [[ "${1:-}" == --prepare-stage ]]; then
  preparation=staged
  shift
fi
original_args=("$@")
declare -A selected_session_daemons
set_session_daemon_selection "${PLAINROOT_HEADLESS_DAEMONS-settingsd}"
HYPRLAND_BIN="${HYPRLAND_BIN:-Hyprland}"
HYPRCTL_BIN="${HYPRCTL_BIN:-hyprctl}"
MONITOR_COUNT="${PLAINROOT_HEADLESS_MONITOR_COUNT:-1}"
MONITOR_MODE="${PLAINROOT_HEADLESS_MONITOR_MODE:-1920x1080@60}"
SOFTWARE_VULKAN=1
APP_COMMAND=()

usage() {
  cat <<EOF
Usage: ${0##*/} [DAEMON OPTIONS] [--monitors COUNT] [--mode WIDTHxHEIGHT@HZ] [--hardware-vulkan] -- APP [ARGS...]

Attempt to run APP in private headless Hyprland. Some Hyprland/Aquamarine
builds still require a DRM allocator and cannot run with this isolated,
seat-free setup. Logs are retained under
\$HOME/plainroot-debug-data/headless-sessions. Vulkan clients use lavapipe by
default. Run through 'just headless-session' to use staged Plainroot libraries.
EOF
  print_session_preflight_options
  print_session_daemon_options
  printf 'The default is settingsd. Set PLAINROOT_HEADLESS_DAEMONS to choose a starting list.\n'
}

while (($#)); do
  case "$1" in
    --plan) session_plan_only=1; shift ;;
    --json) session_json=1; shift ;;
    --existing-only) session_existing_only=1; shift ;;
    --daemons|--daemons=*|--enable-daemon|--enable-daemon=*|--disable-daemon|--disable-daemon=*|--require-daemon|--require-daemon=*)
      apply_session_daemon_option "$@"
      shift "$session_daemon_option_args"
      ;;
    --monitors|-m)
      (($# >= 2)) || { usage >&2; exit 2; }
      MONITOR_COUNT="$2"; shift 2 ;;
    --monitors=*) MONITOR_COUNT="${1#*=}"; shift ;;
    --mode)
      (($# >= 2)) || { usage >&2; exit 2; }
      MONITOR_MODE="$2"; shift 2 ;;
    --mode=*) MONITOR_MODE="${1#*=}"; shift ;;
    --hardware-vulkan) SOFTWARE_VULKAN=0; shift ;;
    --)
      shift
      APP_COMMAND=("$@")
      break
      ;;
    --help|-h) usage; exit 0 ;;
    *) printf 'error: unknown argument: %s\n' "$1" >&2; usage >&2; exit 2 ;;
  esac
done
export_session_daemon_selection PLAINROOT_HEADLESS_DAEMONS
session_daemon_selection=$PLAINROOT_HEADLESS_DAEMONS
export_required_session_daemons
validate_session_output_options

[[ "$MONITOR_COUNT" =~ ^[1-8]$ ]] || {
  printf 'error: monitor count must be an integer from 1 to 8\n' >&2; exit 2;
}
[[ "$MONITOR_MODE" =~ ^[0-9]{3,4}x[0-9]{3,4}(@[0-9]{2,3})?$ ]] || {
  printf 'error: monitor mode must look like 1920x1080@60\n' >&2; exit 2;
}
((${#APP_COMMAND[@]})) || {
  printf 'error: pass the application to run after --\n' >&2; usage >&2; exit 2;
}
resolve_session_preparation "$preparation"
if ((session_plan_only)); then
  program="$(resolve_staged_program "$ROOT_DIR" "${APP_COMMAND[0]}" "$stage_prefix")" || program="${APP_COMMAND[0]}"
  session_plan headless "$session_daemon_selection" "$program" "$(session_command_path "$HYPRLAND_BIN")" \
    monitor_count "$MONITOR_COUNT" monitor_mode "$MONITOR_MODE" software_vulkan "$SOFTWARE_VULKAN"
  exit
fi
enforce_session_preparation

resolve_executable() {
  local name="$1"
  if [[ "$name" == */* ]]; then
    [[ "$name" == /* ]] || name="$ROOT_DIR/$name"
    [[ -x "$name" ]] || { printf 'error: executable not found: %s\n' "$name" >&2; return 1; }
    printf '%s\n' "$name"
  else
    command -v -- "$name" || { printf 'error: executable not found in PATH: %s\n' "$name" >&2; return 1; }
  fi
}

HYPRLAND_BIN="$(resolve_executable "$HYPRLAND_BIN")"
HYPRCTL_BIN="$(resolve_executable "$HYPRCTL_BIN")"
command -v dbus-run-session >/dev/null 2>&1 || { printf 'error: dbus-run-session is required\n' >&2; exit 1; }
command -v gdbus >/dev/null 2>&1 || { printf 'error: gdbus is required\n' >&2; exit 1; }
command -v python3 >/dev/null 2>&1 || { printf 'error: python3 is required\n' >&2; exit 1; }
if [[ "$preparation" == staged ]]; then
  PLAINROOT_SESSION_EXISTING_ONLY=$session_existing_only \
    exec "$ROOT_DIR/scripts/run-staged.sh" "$ROOT_DIR/scripts/headless-session.sh" "${original_args[@]}"
fi
prepare_staged_program "$ROOT_DIR" "${APP_COMMAND[@]}"
APP_COMMAND=("${staged_command[@]}")

ARTIFACT_ROOT="${PLAINROOT_HEADLESS_ARTIFACT_ROOT:-$HOME/plainroot-debug-data/headless-sessions}"
mkdir -p -- "$ARTIFACT_ROOT"
RUN_DIR="$(mktemp -d "$ARTIFACT_ROOT/run-$(date -u +%Y%m%dT%H%M%SZ)-XXXXXX")"
begin_session_result headless "$RUN_DIR" "$build_root" "$PLAINROOT_STAGED_PREFIX"
RUN_DIR="$PLAINROOT_SESSION_ARTIFACT_DIR"
RUNTIME_DIR=""
cleanup_runtime() {
  local status=$?
  [[ -z "$RUNTIME_DIR" ]] || rm -rf -- "$RUNTIME_DIR"
  finish_session_result "$status"
}
trap cleanup_runtime EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
chmod 700 "$RUN_DIR"
mkdir -m 700 "$RUN_DIR/config" "$RUN_DIR/data" "$RUN_DIR/cache" "$RUN_DIR/state" "$RUN_DIR/home"

# Keep only transient sockets in the short runtime directory. Build and
# persistent session artifacts remain in the workspace and home directory.
RUNTIME_BASE="${PLAINROOT_HEADLESS_RUNTIME_BASE:-${XDG_RUNTIME_DIR:-}}"
if [[ -z "$RUNTIME_BASE" || ! -d "$RUNTIME_BASE" || ! -w "$RUNTIME_BASE" ||
      "$(stat -c '%u' -- "$RUNTIME_BASE" 2>/dev/null || true)" != "$UID" ]]; then
  RUNTIME_BASE="${TMPDIR:-/tmp}"
fi
[[ -d "$RUNTIME_BASE" && -w "$RUNTIME_BASE" ]] || {
  printf 'error: no writable runtime base is available for private Wayland sockets\n' >&2; exit 1;
}
RUNTIME_DIR="$(mktemp -d "$RUNTIME_BASE/pr.XXXXXX")"
chmod 700 "$RUNTIME_DIR"
if (( ${#RUNTIME_DIR} + 82 >= 108 )); then
  printf 'error: runtime path is too long for Wayland and Hyprland sockets: %s\n' "$RUNTIME_DIR" >&2
  exit 1
fi

if ((SOFTWARE_VULKAN)); then
  VULKAN_ICD="${PLAINROOT_HEADLESS_VULKAN_ICD:-/usr/share/vulkan/icd.d/lvp_icd.x86_64.json}"
  if [[ ! -r "$VULKAN_ICD" ]]; then
    printf 'error: software Vulkan ICD not found: %s\n' "$VULKAN_ICD" >&2
    printf 'Install lavapipe or pass --hardware-vulkan explicitly.\n' >&2
      exit 1
  fi
else
  VULKAN_ICD=""
fi

cat > "$RUN_DIR/hyprland.lua" <<'LUA'
hl.config({
    general = { gaps_in = 0, gaps_out = 0, border_size = 1, layout = "dwindle" },
    decoration = {
        rounding = 0,
        active_opacity = 1.0,
        inactive_opacity = 1.0,
        shadow = { enabled = false },
        blur = { enabled = false },
    },
    animations = { enabled = false },
    misc = { disable_hyprland_logo = true, disable_splash_rendering = true },
    xwayland = { enabled = false },
})
hl.bind("ALT + SUPER + SHIFT + Q", hl.dsp.exit())
LUA
write_disabled_session_activations "$RUNTIME_DIR/disabled-services"

cat > "$RUNTIME_DIR/dbus-session.conf" <<EOF
<busconfig>
  <type>session</type>
  <listen>unix:dir=$RUNTIME_DIR</listen>
  <auth>EXTERNAL</auth>
  <servicedir>$RUNTIME_DIR/disabled-services</servicedir>
  <standard_session_servicedirs/>
  <policy context="default">
    <allow send_destination="*" eavesdrop="true"/>
    <allow eavesdrop="true"/>
    <allow own="*"/>
  </policy>
</busconfig>
EOF
{
  printf 'backend=Hyprland headless\nmonitor_count=%s\nmonitor_mode=%s\n' "$MONITOR_COUNT" "$MONITOR_MODE"
  printf 'software_vulkan=%s\nvulkan_icd=%s\nstaged_prefix=%s\n' \
    "$SOFTWARE_VULKAN" "${VULKAN_ICD:-system default}" "$PLAINROOT_STAGED_PREFIX"
  printf 'daemons=%s\n' "$PLAINROOT_HEADLESS_DAEMONS"
  printf 'application=%s\n' "${APP_COMMAND[0]}"
} > "$RUN_DIR/session.txt"

export XDG_RUNTIME_DIR="$RUNTIME_DIR"
export XDG_CONFIG_HOME="$RUN_DIR/config" XDG_DATA_HOME="$RUN_DIR/data"
export XDG_CACHE_HOME="$RUN_DIR/cache" XDG_STATE_HOME="$RUN_DIR/state"
export HOME="$RUN_DIR/home"
export XDG_SESSION_TYPE=wayland XDG_CURRENT_DESKTOP=Hyprland DESKTOP_SESSION=hyprland
export GSETTINGS_BACKEND=memory
export HYPRLAND_NO_SD_VARS=1 HYPRLAND_NO_SD_TARGET=1 HYPRLAND_NO_SD_NOTIFY=1
# Keep the test compositor from opening the host seat or KMS device. In some
# libseat builds, "none" is reported as an unsupported backend; that is
# expected here and is safer than falling back to a host seat.
export LIBSEAT_BACKEND=none AQ_NO_KMS_REQUIREMENT=1
export AQ_DRM_DEVICES="$RUNTIME_DIR/no-physical-drm-device"
export LIBGL_ALWAYS_SOFTWARE=1
unset WAYLAND_DISPLAY WAYLAND_SOCKET DISPLAY HYPRLAND_INSTANCE_SIGNATURE HYPRLAND_CMD
if ((SOFTWARE_VULKAN)); then
  export VK_ICD_FILENAMES="$VULKAN_ICD" VK_DRIVER_FILES="$VULKAN_ICD"
fi

printf 'Headless session artifacts: %s\n' "$RUN_DIR"
printf 'Staged Plainroot prefix: %s\n' "$PLAINROOT_STAGED_PREFIX"
printf 'Selected headless daemons: %s\n' "$PLAINROOT_HEADLESS_DAEMONS"
printf 'Starting %s monitor(s) at %s\n' "$MONITOR_COUNT" "$MONITOR_MODE"
set +e
dbus-run-session --config-file="$RUNTIME_DIR/dbus-session.conf" -- \
  "$ROOT_DIR/scripts/headless-session-inner.sh" \
  "$RUNTIME_DIR" "$RUN_DIR" "$HYPRLAND_BIN" "$HYPRCTL_BIN" \
  "$MONITOR_COUNT" "$MONITOR_MODE" "${APP_COMMAND[@]}"
session_status=$?
set -e
printf 'Headless session logs: %s\n' "$RUN_DIR"
exit "$session_status"
