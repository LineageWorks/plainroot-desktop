#!/usr/bin/env bash
set -Eeuo pipefail

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
# Debug sessions launch workspace-built consumers from inside Hyprland. An
# inherited staged-session LD_LIBRARY_PATH takes precedence over their RUNPATH
# and can load older staged ABIs, so prefer the configured workspace builds.
WORKSPACE_LIBRARY_PATH=""
for library_directory in "$ROOT_DIR"/build/*; do
  [[ -f "$library_directory/meson-private/coredata.dat" ]] || continue
  WORKSPACE_LIBRARY_PATH+="${WORKSPACE_LIBRARY_PATH:+:}$library_directory"
done
if [[ -n "$WORKSPACE_LIBRARY_PATH" ]]; then
  export LD_LIBRARY_PATH="$WORKSPACE_LIBRARY_PATH${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
fi
HYPRLAND_BIN="${HYPRLAND_BIN:-Hyprland}"
MONITOR_COUNT="${PLAINROOT_DEBUG_MONITOR_COUNT:-1}"
EXIT_SESSION_ON_APP_EXIT="${PLAINROOT_DEBUG_EXIT_SESSION_ON_APP_EXIT:-0}"
SKIP_WALLPAPERD="${PLAINROOT_DEBUG_SKIP_WALLPAPERD:-0}"
DEVICE_PROFILE=""
DEVICE_SIZE=""
DEVICE_WIDTH=""
DEVICE_HEIGHT=""
DEBUG_MONITOR_SCALE="1.0"
DEVICE_TRANSFORM=0
DEVICE_RENDERED_WIDTH=""
DEVICE_RENDERED_HEIGHT=""
ORIENTATION_OVERRIDE=""
DEBUG_APP_COMMAND=()
HOST_HYPRLAND_INSTANCE_SIGNATURE="${HYPRLAND_INSTANCE_SIGNATURE:-}"
usage() {
  printf 'Usage: %s [--monitors COUNT] [PROFILE] [--orientation portrait|landscape] [-- APP [ARGS...]]\n' "${0##*/}"
  printf '  PROFILE is one of --phone, --tablet, --laptop, or their *-size WxH forms.\n'
  printf '  COUNT includes the nested display and may be from 1 to 8 (default: 1).\n'
  printf '  --phone uses a floating 390x844 native-mode window.\n'
  printf '  --phone-size overrides its size, for example 412x915.\n'
  printf '  --tablet uses a floating 768x1024 native-mode window.\n'
  printf '  --tablet-size overrides its size, for example 800x1024.\n'
  printf '  --laptop uses a floating 1366x768 native-mode window.\n'
  printf '  --laptop-size overrides its size, for example 1440x900.\n'
  printf '  --orientation rotates the nested monitor while keeping native-mode dimensions.\n'
  printf '  Without an override, orientation follows the profile dimensions.\n'
  printf '  -- APP [ARGS...] starts an additional consumer in the nested session; its output is saved in the debug-session state directory.\n'
  printf '  wallpaperd starts automatically; set PLAINROOT_DEBUG_SKIP_WALLPAPERD=1 for app-only profiles.\n'
  printf '  Wallpaperd runs config-free; set PLAINROOT_WALLPAPERD_CONFIG to test a legacy config.\n'
  printf '  Device profiles require a Hyprland host session.\n'
}
while (($#)); do
  case "$1" in
    --monitors|-m)
      if (($# < 2)); then
        usage >&2
        exit 2
      fi
      MONITOR_COUNT="$2"
      shift 2
      ;;
    --monitors=*)
      MONITOR_COUNT="${1#*=}"
      shift
      ;;
    --phone)
      if [[ -n "$DEVICE_PROFILE" && "$DEVICE_PROFILE" != phone ]]; then
        printf 'error: choose only one device profile\n' >&2
        exit 2
      fi
      DEVICE_PROFILE=phone
      DEVICE_SIZE="390x844"
      shift
      ;;
    --phone-size)
      if (($# < 2)); then
        usage >&2
        exit 2
      fi
      if [[ -n "$DEVICE_PROFILE" && "$DEVICE_PROFILE" != phone ]]; then
        printf 'error: choose only one device profile\n' >&2
        exit 2
      fi
      DEVICE_PROFILE=phone
      DEVICE_SIZE="$2"
      shift 2
      ;;
    --phone-size=*)
      if [[ -n "$DEVICE_PROFILE" && "$DEVICE_PROFILE" != phone ]]; then
        printf 'error: choose only one device profile\n' >&2
        exit 2
      fi
      DEVICE_PROFILE=phone
      DEVICE_SIZE="${1#*=}"
      shift
      ;;
    --tablet)
      if [[ -n "$DEVICE_PROFILE" && "$DEVICE_PROFILE" != tablet ]]; then
        printf 'error: choose only one device profile\n' >&2
        exit 2
      fi
      DEVICE_PROFILE=tablet
      DEVICE_SIZE="768x1024"
      shift
      ;;
    --tablet-size)
      if (($# < 2)); then
        usage >&2
        exit 2
      fi
      if [[ -n "$DEVICE_PROFILE" && "$DEVICE_PROFILE" != tablet ]]; then
        printf 'error: choose only one device profile\n' >&2
        exit 2
      fi
      DEVICE_PROFILE=tablet
      DEVICE_SIZE="$2"
      shift 2
      ;;
    --tablet-size=*)
      if [[ -n "$DEVICE_PROFILE" && "$DEVICE_PROFILE" != tablet ]]; then
        printf 'error: choose only one device profile\n' >&2
        exit 2
      fi
      DEVICE_PROFILE=tablet
      DEVICE_SIZE="${1#*=}"
      shift
      ;;
    --laptop)
      if [[ -n "$DEVICE_PROFILE" && "$DEVICE_PROFILE" != laptop ]]; then
        printf 'error: choose only one device profile\n' >&2
        exit 2
      fi
      DEVICE_PROFILE=laptop
      DEVICE_SIZE="1366x768"
      shift
      ;;
    --laptop-size)
      if (($# < 2)); then
        usage >&2
        exit 2
      fi
      if [[ -n "$DEVICE_PROFILE" && "$DEVICE_PROFILE" != laptop ]]; then
        printf 'error: choose only one device profile\n' >&2
        exit 2
      fi
      DEVICE_PROFILE=laptop
      DEVICE_SIZE="$2"
      shift 2
      ;;
    --laptop-size=*)
      if [[ -n "$DEVICE_PROFILE" && "$DEVICE_PROFILE" != laptop ]]; then
        printf 'error: choose only one device profile\n' >&2
        exit 2
      fi
      DEVICE_PROFILE=laptop
      DEVICE_SIZE="${1#*=}"
      shift
      ;;
    --orientation)
      if (($# < 2)); then
        usage >&2
        exit 2
      fi
      if [[ "$2" != portrait && "$2" != landscape ]]; then
        printf 'error: orientation must be portrait or landscape\n' >&2
        exit 2
      fi
      ORIENTATION_OVERRIDE="$2"
      shift 2
      ;;
    --orientation=*)
      ORIENTATION_OVERRIDE="${1#*=}"
      if [[ "$ORIENTATION_OVERRIDE" != portrait && "$ORIENTATION_OVERRIDE" != landscape ]]; then
        printf 'error: orientation must be portrait or landscape\n' >&2
        exit 2
      fi
      shift
      ;;
    --)
      shift
      if (($# == 0)); then
        printf 'error: -- must be followed by an application command\n' >&2
        exit 2
      fi
      DEBUG_APP_COMMAND=("$@")
      break
      ;;
    --help|-h)
      usage
      exit 0
      ;;
    *)
      printf 'error: unknown argument: %s\n' "$1" >&2
      usage >&2
      exit 2
      ;;
  esac
done
if [[ ! "$MONITOR_COUNT" =~ ^[1-8]$ ]]; then
  printf 'error: monitor count must be an integer from 1 to 8\n' >&2
  exit 2
fi
if [[ "$SKIP_WALLPAPERD" != 0 && "$SKIP_WALLPAPERD" != 1 ]]; then
  printf 'error: PLAINROOT_DEBUG_SKIP_WALLPAPERD must be 0 or 1\n' >&2
  exit 2
fi
if [[ ! "$EXIT_SESSION_ON_APP_EXIT" =~ ^[01]$ ]]; then
  printf 'error: PLAINROOT_DEBUG_EXIT_SESSION_ON_APP_EXIT must be 0 or 1\n' >&2
  exit 2
fi
if [[ "$EXIT_SESSION_ON_APP_EXIT" == 1 && ${#DEBUG_APP_COMMAND[@]} -eq 0 ]]; then
  printf 'error: exit-on-app-exit requires a consumer command after --\n' >&2
  exit 2
fi
if [[ -n "$DEVICE_SIZE" ]]; then
  if [[ ! "$DEVICE_SIZE" =~ ^([0-9]{3,4})x([0-9]{3,4})$ ]]; then
    printf 'error: device size must be WIDTHxHEIGHT, from 240 to 8192 pixels per side\n' >&2
    exit 2
  fi
  DEVICE_WIDTH=$((10#${BASH_REMATCH[1]}))
  DEVICE_HEIGHT=$((10#${BASH_REMATCH[2]}))
  if ((DEVICE_WIDTH < 240 || DEVICE_WIDTH > 8192 ||
       DEVICE_HEIGHT < 240 || DEVICE_HEIGHT > 8192)); then
    printf 'error: device size must be WIDTHxHEIGHT, from 240 to 8192 pixels per side\n' >&2
    exit 2
  fi
fi
if [[ -n "$ORIENTATION_OVERRIDE" && -z "$DEVICE_PROFILE" ]]; then
  printf 'error: --orientation requires a device profile or custom profile size\n' >&2
  exit 2
fi
if [[ -n "$ORIENTATION_OVERRIDE" ]]; then
  DEVICE_ORIENTATION="$ORIENTATION_OVERRIDE"
elif [[ -n "$DEVICE_PROFILE" ]]; then
  if ((DEVICE_WIDTH > DEVICE_HEIGHT)); then
    DEVICE_ORIENTATION=landscape
  else
    DEVICE_ORIENTATION=portrait
  fi
fi
if [[ -n "$DEVICE_PROFILE" ]]; then
  DEVICE_RENDERED_WIDTH="$DEVICE_WIDTH"
  DEVICE_RENDERED_HEIGHT="$DEVICE_HEIGHT"
  if { [[ "$DEVICE_ORIENTATION" == landscape ]] && ((DEVICE_WIDTH < DEVICE_HEIGHT)); } ||
      { [[ "$DEVICE_ORIENTATION" == portrait ]] && ((DEVICE_WIDTH > DEVICE_HEIGHT)); }; then
    # Preserve the selected output mode and rotate the nested monitor. At scale 1,
    # Wayland clients then see swapped logical dimensions with unchanged mode pixels.
    DEVICE_TRANSFORM=1
    DEVICE_RENDERED_WIDTH="$DEVICE_HEIGHT"
    DEVICE_RENDERED_HEIGHT="$DEVICE_WIDTH"
  fi
fi
if [[ -n "$DEVICE_PROFILE" ]]; then
  if [[ -z "$HOST_HYPRLAND_INSTANCE_SIGNATURE" ]]; then
    printf 'error: device profiles require a Hyprland host session to size the floating window\n' >&2
    exit 1
  fi
  if ! HOST_HYPRCTL_BIN="$(command -v hyprctl)" || ! command -v python3 >/dev/null 2>&1; then
    printf 'error: device profiles require hyprctl and python3\n' >&2
    exit 1
  fi
fi
if ((${#DEBUG_APP_COMMAND[@]})); then
  if [[ "${DEBUG_APP_COMMAND[0]}" == */* && "${DEBUG_APP_COMMAND[0]}" != /* ]]; then
    DEBUG_APP_COMMAND[0]="$ROOT_DIR/${DEBUG_APP_COMMAND[0]#./}"
  fi
  if [[ "${DEBUG_APP_COMMAND[0]}" == */* ]]; then
    if [[ ! -x "${DEBUG_APP_COMMAND[0]}" ]]; then
      printf 'error: consumer executable not found or not executable: %s\n' \
        "${DEBUG_APP_COMMAND[0]}" >&2
      exit 1
    fi
  elif ! command -v "${DEBUG_APP_COMMAND[0]}" >/dev/null 2>&1; then
    printf 'error: consumer executable not found in PATH: %s\n' \
      "${DEBUG_APP_COMMAND[0]}" >&2
    exit 1
  fi
fi
WALLPAPERD_BIN="${PLAINROOT_WALLPAPERD_BIN:-$ROOT_DIR/build/plainroot-wallpaperd/plainroot-wallpaperd}"
APPEARANCE_BIN="${PLAINROOT_APPEARANCE_BIN:-$ROOT_DIR/build/plainroot-appearance/plainroot-appearance}"
EDITOR_BIN="${PLAINROOT_EDITOR_BIN:-$ROOT_DIR/build/plainroot-editor/plainroot-editor}"
CALCULATOR_BIN="${PLAINROOT_CALCULATOR_BIN:-$ROOT_DIR/build/plainroot-calculator/plainroot-calculator}"
SYSTEM_MONITOR_BIN="${PLAINROOT_SYSTEM_MONITOR_BIN:-$ROOT_DIR/build/plainroot-system-monitor/plainroot-system-monitor}"
SETTINGSD_BIN="${PLAINROOT_SETTINGSD_BIN:-$ROOT_DIR/build/plainroot-settingsd/plainroot-settingsd}"
HOST_RUNTIME_DIR="${XDG_RUNTIME_DIR:-}"
PARENT_WAYLAND_DISPLAY="${WAYLAND_DISPLAY:-}"
WALLPAPERD_CONFIG=""
if [[ -n "${PLAINROOT_WALLPAPERD_CONFIG:-}" ]]; then
  WALLPAPERD_CONFIG="$PLAINROOT_WALLPAPERD_CONFIG"
  if [[ "$WALLPAPERD_CONFIG" != /* ]]; then
    WALLPAPERD_CONFIG="$ROOT_DIR/$WALLPAPERD_CONFIG"
  fi
fi
cd -- "$ROOT_DIR"

if [[ -z "$HOST_RUNTIME_DIR" || ! -d "$HOST_RUNTIME_DIR" ]]; then
  printf 'error: debug-session must start inside an active Wayland session\n' >&2
  exit 1
fi
if [[ -z "$PARENT_WAYLAND_DISPLAY" ]]; then
  printf 'error: WAYLAND_DISPLAY is required; debug-session only runs nested\n' >&2
  exit 1
fi
if [[ "$PARENT_WAYLAND_DISPLAY" = /* ]]; then
  PARENT_WAYLAND_SOCKET="$PARENT_WAYLAND_DISPLAY"
else
  PARENT_WAYLAND_SOCKET="$HOST_RUNTIME_DIR/$PARENT_WAYLAND_DISPLAY"
fi
if [[ ! -S "$PARENT_WAYLAND_SOCKET" ]]; then
  printf 'error: host Wayland socket is unavailable: %s\n' \
    "$PARENT_WAYLAND_SOCKET" >&2
  exit 1
fi
if [[ "$(stat -c '%u' -- "$HOST_RUNTIME_DIR")" != "$UID" ]]; then
  printf 'error: XDG_RUNTIME_DIR is not owned by the current user: %s\n' \
    "$HOST_RUNTIME_DIR" >&2
  exit 1
fi

if [[ "$HYPRLAND_BIN" != */* ]]; then
  if ! HYPRLAND_BIN="$(command -v "$HYPRLAND_BIN")"; then
    printf 'error: Hyprland executable not found; set HYPRLAND_BIN\n' >&2
    exit 1
  fi
elif [[ ! -x "$HYPRLAND_BIN" ]]; then
  printf 'error: Hyprland executable is not executable: %s\n' "$HYPRLAND_BIN" >&2
  exit 1
fi

if [[ ! -x "$WALLPAPERD_BIN" ]]; then
  printf 'error: build-tree wallpaperd not found: %s\nRun `just build` first.\n' \
    "$WALLPAPERD_BIN" >&2
  exit 1
fi
if ((${#DEBUG_APP_COMMAND[@]})) &&
    [[ "${DEBUG_APP_COMMAND[0]}" == "$WALLPAPERD_BIN" ]]; then
  printf 'error: debug-session starts wallpaperd automatically; omit it after -- and set PLAINROOT_WALLPAPERD_CONFIG only for legacy config testing\n' >&2
  exit 2
fi
if [[ ! -x "$APPEARANCE_BIN" ]]; then
  printf 'error: build-tree plainroot-editor not found: %s\nRun `just build` first.\n' \
    "$APPEARANCE_BIN" >&2
  exit 1
fi

if [[ ! -x "$EDITOR_BIN" ]]; then
  printf 'error: build-tree plainroot-editor not found: %s\nRun `just build` first.\n' \
    "$EDITOR_BIN" >&2
  exit 1
fi
if [[ ! -x "$CALCULATOR_BIN" ]]; then
  printf 'error: build-tree plainroot-calculator not found: %s\nRun `just build` first.\n' \
    "$CALCULATOR_BIN" >&2
  exit 1
fi
if [[ ! -x "$SYSTEM_MONITOR_BIN" ]]; then
  printf 'error: build-tree plainroot-system-monitor not found: %s\nRun `just build` first.\n' \
    "$SYSTEM_MONITOR_BIN" >&2
  exit 1
fi
if [[ ! -x "$SETTINGSD_BIN" ]]; then
  printf 'error: build-tree plainroot-settingsd not found: %s\nRun `just build` first.\n' \
    "$SETTINGSD_BIN" >&2
  exit 1
fi
if ! command -v wezterm >/dev/null 2>&1; then
  printf 'error: wezterm is required for the debug session\n' >&2
  exit 1
fi
for command_name in dbus-run-session dbus-update-activation-environment gdbus; do
  if ! command -v "$command_name" >/dev/null 2>&1; then
    printf 'error: %s is required for an isolated debug session\n' \
      "$command_name" >&2
    exit 1
  fi
done
if [[ -n "$WALLPAPERD_CONFIG" && ! -f "$WALLPAPERD_CONFIG" ]]; then
  printf 'error: wallpaperd config not found: %s\n' \
    "$WALLPAPERD_CONFIG" >&2
  exit 1
fi

export PLAINROOT_WALLPAPERD_BIN="$WALLPAPERD_BIN"
export PLAINROOT_APPEARANCE_BIN="$APPEARANCE_BIN"
export PLAINROOT_EDITOR_BIN="$EDITOR_BIN"
export PLAINROOT_CALCULATOR_BIN="$CALCULATOR_BIN"
export PLAINROOT_SYSTEM_MONITOR_BIN="$SYSTEM_MONITOR_BIN"
export PLAINROOT_WALLPAPERD_CONFIG="$WALLPAPERD_CONFIG"
export PLAINROOT_DEBUG_SKIP_WALLPAPERD="$SKIP_WALLPAPERD"
export PLAINROOT_DEBUG_PIPEWIRE_RUNTIME_DIR="$HOST_RUNTIME_DIR"
export PLAINROOT_WALLPAPERD_INSTANCE_ID="plainroot-debug"
export PLAINROOT_DEBUG_MONITOR_COUNT="$MONITOR_COUNT"
export PLAINROOT_DEBUG_MONITOR_SETUP="$ROOT_DIR/scripts/debug-session-monitors.sh"
export PLAINROOT_DEBUG_MONITOR_SCALE="$DEBUG_MONITOR_SCALE"
export PLAINROOT_DEBUG_MONITOR_TRANSFORM="$DEVICE_TRANSFORM"
export PLAINROOT_DEBUG_EXIT_SESSION_ON_APP_EXIT="$EXIT_SESSION_ON_APP_EXIT"

STATE_HOME="${XDG_STATE_HOME:-$HOME/.local/state}"
ISOLATION_ROOT="$STATE_HOME/plainroot/desktop/debug-session"
mkdir -p \
  "$ISOLATION_ROOT/config" \
  "$ISOLATION_ROOT/data" \
  "$ISOLATION_ROOT/cache" \
  "$ISOLATION_ROOT/state"
chmod 700 "$ISOLATION_ROOT" "$ISOLATION_ROOT"/{config,data,cache,state}
DEBUG_SESSION_LOG="$ISOLATION_ROOT/session.log"
: > "$DEBUG_SESSION_LOG"
export PLAINROOT_DEBUG_SESSION_LOG="$DEBUG_SESSION_LOG"

DEBUG_RUNTIME_BASE="${PLAINROOT_DEBUG_RUNTIME_BASE:-$HOST_RUNTIME_DIR}"
if [[ ! -d "$DEBUG_RUNTIME_BASE" || ! -w "$DEBUG_RUNTIME_BASE" ]]; then
  printf 'error: debug runtime base is missing or not writable: %s\n' \
    "$DEBUG_RUNTIME_BASE" >&2
  exit 1
fi
DEBUG_RUNTIME_DIR="$(mktemp -d "$DEBUG_RUNTIME_BASE/d.XXXXXX")"
chmod 700 "$DEBUG_RUNTIME_DIR"
if (( ${#DEBUG_RUNTIME_DIR} + 82 >= 108 )); then
  printf 'error: runtime directory is too long for Hyprland IPC sockets: %s\n' \
    "$DEBUG_RUNTIME_DIR" >&2
  rmdir -- "$DEBUG_RUNTIME_DIR"
  exit 1
fi

cat > "$DEBUG_RUNTIME_DIR/dbus-session.conf" <<EOF
<busconfig>
  <type>session</type>
  <listen>unix:dir=$DEBUG_RUNTIME_DIR</listen>
  <auth>EXTERNAL</auth>
  <!-- Permit normal D-Bus activation inside this private session bus. -->
  <standard_session_servicedirs/>
  <policy context="default">
    <allow send_destination="*" eavesdrop="true"/>
    <allow eavesdrop="true"/>
    <allow own="*"/>
  </policy>
</busconfig>
EOF

cleanup() {
  "$WALLPAPERD_BIN" --stop >/dev/null 2>&1 || true
  local wallpaperd_log="$DEBUG_RUNTIME_DIR/plainroot-wallpaperd.plainroot-debug.log"
  if [[ -f "$wallpaperd_log" ]]; then
    if cp -- "$wallpaperd_log" "$ISOLATION_ROOT/wallpaperd.log"; then
      printf 'Wallpaperd log saved: %s/wallpaperd.log\n' "$ISOLATION_ROOT"
    fi
  fi
  local log_path
  for log_path in "$DEBUG_RUNTIME_DIR"/hypr/*/hyprland.log; do
    if [[ -f "$log_path" ]]; then
      if cp -- "$log_path" "$ISOLATION_ROOT/hyprland.log"; then
        printf 'Hyprland log saved: %s/hyprland.log\n' "$ISOLATION_ROOT"
      fi
      break
    fi
  done
  rm -rf -- "$DEBUG_RUNTIME_DIR"
}
trap cleanup EXIT

export XDG_RUNTIME_DIR="$DEBUG_RUNTIME_DIR"
export PLAINROOT_DEBUG_SESSION_RUNTIME_DIR="$DEBUG_RUNTIME_DIR"
export XDG_CONFIG_HOME="$ISOLATION_ROOT/config"
export XDG_DATA_HOME="$ISOLATION_ROOT/data"
export XDG_CACHE_HOME="$ISOLATION_ROOT/cache"
export XDG_STATE_HOME="$ISOLATION_ROOT/state"
export GSETTINGS_BACKEND=memory
export HYPRLAND_NO_SD_VARS=1
export HYPRLAND_NO_SD_TARGET=1
export HYPRLAND_NO_SD_NOTIFY=1
# libseat 0.9.1 rejects unknown explicit backends. Aquamarine then skips its
# optional DRM/session backend, leaving this compositor nested on Wayland only.
export LIBSEAT_BACKEND=none
# Aquamarine connects to this host socket as its nested display backend. The
# compositor then publishes its own Wayland socket inside DEBUG_RUNTIME_DIR.
export WAYLAND_DISPLAY="$PARENT_WAYLAND_SOCKET"

if ((${#DEBUG_APP_COMMAND[@]})); then
  DEBUG_APP_LAUNCHER="$DEBUG_RUNTIME_DIR/launch-consumer.sh"
  DEBUG_APP_LOG="$ISOLATION_ROOT/consumer.log"
  DEBUG_APP_EXIT_STATUS_FILE="$ISOLATION_ROOT/consumer.exit-status"
  {
    printf '#!/usr/bin/env bash\nset -uo pipefail\nconsumer_command=('
    for argument in "${DEBUG_APP_COMMAND[@]}"; do
      printf ' %q' "$argument"
    done
    printf ')\nconsumer_status_file=%q\n' "$DEBUG_APP_EXIT_STATUS_FILE"
    printf '"${consumer_command[@]}" >> %q 2>&1\n' "$DEBUG_APP_LOG"
    cat <<'EOF'
consumer_status=$?
printf '%s\n' "$consumer_status" > "$consumer_status_file" || exit 125
if [[ "${PLAINROOT_DEBUG_EXIT_SESSION_ON_APP_EXIT:-0}" == 1 ]]; then
  runtime_dir="${XDG_RUNTIME_DIR:-}"
  owned_runtime_dir="${PLAINROOT_DEBUG_SESSION_RUNTIME_DIR:-}"
  instance_signature="${HYPRLAND_INSTANCE_SIGNATURE:-}"
  if [[ "$runtime_dir" == "$owned_runtime_dir" &&
        "${runtime_dir##*/}" =~ ^d\.[A-Za-z0-9]{6}$ &&
        "$instance_signature" =~ ^[A-Za-z0-9_]+$ &&
        -S "$runtime_dir/hypr/$instance_signature/.socket.sock" ]]; then
    if ! hyprctl --instance "$instance_signature" \
        eval 'hl.dispatch(hl.dsp.exit())'; then
      printf 'error: could not exit the owned nested debug session\n' >&2
    fi
  else
    printf 'error: refusing to exit a session outside this debug runtime\n' >&2
  fi
fi
exit "$consumer_status"
EOF
  } > "$DEBUG_APP_LAUNCHER"
  : > "$DEBUG_APP_LOG"
  chmod 700 "$DEBUG_APP_LAUNCHER"
  export PLAINROOT_DEBUG_APP_LAUNCHER="$DEBUG_APP_LAUNCHER"
  printf 'Consumer output: %s\n' "$DEBUG_APP_LOG"
fi

printf 'Starting nested debug Hyprland: %s\n' "$HYPRLAND_BIN"
printf 'Hyprland config: %s/config/hyprland-debug.lua\n' "$ROOT_DIR"
printf 'Nested monitor scale: %s\n' "$DEBUG_MONITOR_SCALE"
if [[ "$SKIP_WALLPAPERD" == 1 ]]; then
  printf 'Wallpaperd startup: skipped for app-only profile\n'
else
  if [[ -n "$WALLPAPERD_CONFIG" ]]; then
    printf 'Wallpaperd mode: legacy config %s\n' "$WALLPAPERD_CONFIG"
  else
    printf 'Wallpaperd mode: Settingsd, black for unassigned outputs\n'
  fi
fi
printf 'Nested monitor count: %s\n' "$MONITOR_COUNT"
if [[ -n "$DEVICE_PROFILE" ]]; then
  printf 'Display profile: %s, orientation %s, transform %s\n' \
    "$DEVICE_PROFILE" "$DEVICE_ORIENTATION" "$DEVICE_TRANSFORM"
  printf '  Native mode / host window: %sx%s\n' "$DEVICE_WIDTH" "$DEVICE_HEIGHT"
  printf '  Logical render area: %sx%s\n' \
    "$DEVICE_RENDERED_WIDTH" "$DEVICE_RENDERED_HEIGHT"
fi
printf 'Runtime and user data: %s\n' "$DEBUG_RUNTIME_DIR"
printf 'Private XDG data: %s\n' "$ISOLATION_ROOT"
printf 'Debug session log: %s\n' "$DEBUG_SESSION_LOG"

NESTED_HYPRLAND_PID_FILE="$DEBUG_RUNTIME_DIR/nested-hyprland.pid"
run_debug_session() {
  dbus-run-session --config-file="$DEBUG_RUNTIME_DIR/dbus-session.conf" -- \
    bash -euo pipefail -c '
  settingsd_bin=$1
  hyprland_bin=$2
  hyprland_config=$3
  nested_pid_file=$4

  "$settingsd_bin" &
  settingsd_pid=$!
  cleanup_settingsd() {
    kill "$settingsd_pid" 2>/dev/null || true
    wait "$settingsd_pid" 2>/dev/null || true
  }
  trap cleanup_settingsd EXIT

  ready=false
  for _ in {1..50}; do
    if ! kill -0 "$settingsd_pid" 2>/dev/null; then
      printf "error: isolated plainroot-settingsd exited during startup\\n" >&2
      exit 1
    fi
    if gdbus call --session --dest org.freedesktop.DBus \
        --object-path /org/freedesktop/DBus \
        --method org.freedesktop.DBus.NameHasOwner org.plainroot.Settingsd \
        2>/dev/null | grep -Fq "(true,)"; then
      ready=true
      break
    fi
    sleep 0.1
  done
  if [[ "$ready" != true ]]; then
    printf "error: isolated plainroot-settingsd did not acquire its D-Bus name\\n" >&2
    exit 1
  fi

  "$hyprland_bin" --config "$hyprland_config" &
  hyprland_pid=$!
  printf "%s\\n" "$hyprland_pid" > "$nested_pid_file"
  wait "$hyprland_pid"
' plainroot-debug "$SETTINGSD_BIN" "$HYPRLAND_BIN" \
    "$ROOT_DIR/config/hyprland-debug.lua" "$NESTED_HYPRLAND_PID_FILE"
}

if [[ -n "$DEVICE_PROFILE" ]]; then
  run_debug_session &
  DEBUG_SESSION_PID=$!
  nested_hyprland_pid=""
  for _ in {1..100}; do
    if [[ -s "$NESTED_HYPRLAND_PID_FILE" ]]; then
      nested_hyprland_pid="$(<"$NESTED_HYPRLAND_PID_FILE")"
      break
    fi
    if ! kill -0 "$DEBUG_SESSION_PID" 2>/dev/null; then
      break
    fi
    sleep 0.1
  done
  if [[ ! "$nested_hyprland_pid" =~ ^[0-9]+$ ]] || \
      ! "$ROOT_DIR/scripts/float-debug-session-window.sh" \
        "$nested_hyprland_pid" "$DEVICE_WIDTH" "$DEVICE_HEIGHT" \
        "$HOST_RUNTIME_DIR" "$HOST_HYPRLAND_INSTANCE_SIGNATURE" "$HOST_HYPRCTL_BIN"; then
    if [[ "$nested_hyprland_pid" =~ ^[0-9]+$ ]]; then
      kill "$nested_hyprland_pid" 2>/dev/null || true
      # Let the supervising shell reap Hyprland and stop settingsd and D-Bus
      # before the EXIT trap removes DEBUG_RUNTIME_DIR. Killing this wrapper
      # directly can orphan the compositor while its Wayland socket is starting.
    else
      kill "$DEBUG_SESSION_PID" 2>/dev/null || true
    fi
    wait "$DEBUG_SESSION_PID" 2>/dev/null || true
    printf 'error: could not float and size the nested Hyprland window\n' >&2
    exit 1
  fi
  wait "$DEBUG_SESSION_PID"
else
  run_debug_session
fi
if [[ "$EXIT_SESSION_ON_APP_EXIT" == 1 ]]; then
  if [[ ! -f "$DEBUG_APP_EXIT_STATUS_FILE" ]]; then
    printf 'error: debug consumer did not report its exit status\n' >&2
    exit 1
  fi
  consumer_exit_status="$(<"$DEBUG_APP_EXIT_STATUS_FILE")"
  if [[ ! "$consumer_exit_status" =~ ^[0-9]{1,3}$ ]] ||
      ((consumer_exit_status > 255)); then
    printf 'error: debug consumer reported an invalid exit status\n' >&2
    exit 1
  fi
  exit "$consumer_exit_status"
fi
