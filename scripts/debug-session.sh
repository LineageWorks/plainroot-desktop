#!/usr/bin/env bash
set -Eeuo pipefail

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
source "$ROOT_DIR/scripts/host-uri-opener.sh"
capture_host_uri_opener
source "$ROOT_DIR/scripts/session-daemon-options.sh"
source "$ROOT_DIR/scripts/session-preflight.sh"
source "$ROOT_DIR/scripts/session-artifacts.sh"
session_plan_only=0 session_json=0 session_existing_only=0
prepare_workspace=0
if [[ "${1:-}" == --prepare-workspace ]]; then
  prepare_workspace=1
  shift
fi
BUILD_ROOT="$(workspace_build_root "$ROOT_DIR")"
CONSUMERS_ROOT="${PLAINROOT_CONSUMERS_ROOT:-$ROOT_DIR/../plainroot-desktop-consumers}"
[[ "$CONSUMERS_ROOT" == /* ]] || CONSUMERS_ROOT="$ROOT_DIR/$CONSUMERS_ROOT"
CONSUMERS_ROOT="$(realpath -m -- "$CONSUMERS_ROOT")"
CONSUMERS_BUILD_ROOT="${PLAINROOT_CONSUMERS_BUILD_ROOT:-$CONSUMERS_ROOT/build}"
[[ "$CONSUMERS_BUILD_ROOT" == /* ]] || CONSUMERS_BUILD_ROOT="$CONSUMERS_ROOT/$CONSUMERS_BUILD_ROOT"
CONSUMERS_BUILD_ROOT="$(realpath -m -- "$CONSUMERS_BUILD_ROOT")"
HYPRLAND_BIN="${HYPRLAND_BIN:-Hyprland}"
MONITOR_COUNT="${PLAINROOT_DEBUG_MONITOR_COUNT:-1}"
EXIT_SESSION_ON_APP_EXIT="${PLAINROOT_DEBUG_EXIT_SESSION_ON_APP_EXIT:-0}"
SKIP_WALLPAPERD="${PLAINROOT_DEBUG_SKIP_WALLPAPERD:-0}"
if [[ ! "$SKIP_WALLPAPERD" =~ ^[01]$ ]]; then
  printf 'error: PLAINROOT_DEBUG_SKIP_WALLPAPERD must be 0 or 1\n' >&2
  exit 2
fi
declare -A selected_session_daemons
set_session_daemon_selection "${PLAINROOT_DEBUG_DAEMONS-settingsd,wallpaperd}"
if [[ "$SKIP_WALLPAPERD" == 1 ]]; then
  selected_session_daemons[wallpaperd]=0
fi
agent_project=${PLAINROOT_DEBUG_PROJECT:-}
host_workspace=""
DEVICE_PROFILE=""
DEVICE_SIZE=""
DEVICE_WIDTH=""
DEVICE_HEIGHT=""
DEBUG_MONITOR_SCALE="1.0"
DEVICE_TRANSFORM=0
DEVICE_RENDERED_WIDTH=""
DEVICE_RENDERED_HEIGHT=""
ORIENTATION_OVERRIDE=""
SPECIAL_WORKSPACE=""
DEBUG_APP_COMMAND=()
HOST_HYPRLAND_INSTANCE_SIGNATURE="${HYPRLAND_INSTANCE_SIGNATURE:-}"
usage() {
  printf 'Usage: %s [DAEMON OPTIONS] [--monitors COUNT] [PROFILE] [--orientation portrait|landscape] [--special-workspace NAME] [-- APP [ARGS...]]\n' "${0##*/}"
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
  printf '  --special-workspace NAME opens the nested window in a named host Hyprland special workspace.\n'
  printf '  -- APP [ARGS...] starts an additional consumer in the nested session; its output is saved in the run artifact directory.\n'
  printf '  --agent-project NAME opens a hidden project workspace with a private application home.\n'
  print_session_preflight_options
  print_session_daemon_options
  printf 'The default is settingsd,wallpaperd. Set PLAINROOT_DEBUG_DAEMONS to choose a starting list.\n'
  printf '  Wallpaperd reads applied wallpaper assignments from isolated Settingsd.\n'
  printf '  Device profiles require a Hyprland host session.\n'
}
while (($#)); do
  case "$1" in
    --agent-project)
      if (($# < 2)) || [[ -z "$2" ]]; then usage >&2; exit 2; fi
      agent_project=$2
      shift 2
      ;;
    --agent-project=*)
      agent_project=${1#*=}
      if [[ -z "$agent_project" ]]; then usage >&2; exit 2; fi
      shift
      ;;
    --plan) session_plan_only=1; shift ;;
    --json) session_json=1; shift ;;
    --existing-only) session_existing_only=1; shift ;;
    --daemons|--daemons=*|--enable-daemon|--enable-daemon=*|--disable-daemon|--disable-daemon=*|--require-daemon|--require-daemon=*)
      apply_session_daemon_option "$@"
      shift "$session_daemon_option_args"
      ;;
    --special-workspace|--special-workspace=*)
      if [[ "$1" == --special-workspace ]]; then
        SPECIAL_WORKSPACE="${2:-}"
        if (($# > 1)); then shift; fi
      else
        SPECIAL_WORKSPACE="${1#*=}"
      fi
      if [[ ! "$SPECIAL_WORKSPACE" =~ ^[A-Za-z0-9][A-Za-z0-9_.-]*$ ]]; then
        printf 'error: provide a special workspace name using letters, numbers, periods, underscores, or hyphens\n' >&2
        exit 2
      fi
      shift
      ;;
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
export_session_daemon_selection PLAINROOT_DEBUG_DAEMONS
session_daemon_selection=$PLAINROOT_DEBUG_DAEMONS
export_required_session_daemons
validate_session_output_options
if [[ ! "$MONITOR_COUNT" =~ ^[1-8]$ ]]; then
  printf 'error: monitor count must be an integer from 1 to 8\n' >&2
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
WALLPAPERD_BIN="${PLAINROOT_WALLPAPERD_BIN:-$BUILD_ROOT/plainroot-wallpaperd/plainroot-wallpaperd}"
if session_daemon_enabled wallpaperd && ((${#DEBUG_APP_COMMAND[@]})) &&
    [[ "$(session_command_path "${DEBUG_APP_COMMAND[0]}")" == "$WALLPAPERD_BIN" ]]; then
  printf 'error: debug-session starts wallpaperd automatically; omit it after --\n' >&2
  exit 2
fi
if [[ -z "$agent_project$SPECIAL_WORKSPACE" && -n "${CODEX_THREAD_ID:-}${CODEX_SESSION_ID:-}" ]]; then
  invocation_dir=${PLAINROOT_DEBUG_INVOCATION_DIR:-$PWD}
  project_root=$(git -C "$invocation_dir" rev-parse --show-toplevel 2>/dev/null || printf '%s' "$invocation_dir")
  agent_project=${project_root##*/}
  agent_project=${agent_project:-${ROOT_DIR##*/}}
  app=${DEBUG_APP_COMMAND[0]:-}
  if [[ ${app##*/} == plainroot-* ]]; then agent_project=${app##*/}; fi
fi
if [[ -n "$agent_project" ]]; then
  if [[ -n "$SPECIAL_WORKSPACE" ]]; then
    printf 'error: choose either --agent-project or --special-workspace\n' >&2
    exit 2
  fi
  # Keep the project recognizable and the workspace selector safe for Hyprland.
  project_slug=$(printf '%s' "$agent_project" | LC_ALL=C tr -cs 'A-Za-z0-9_-' '-' | cut -c1-80)
  if [[ ! "$project_slug" =~ [a-zA-Z0-9_] ]]; then
    printf 'error: project name must contain a letter, digit, or underscore\n' >&2
    exit 2
  fi
  host_workspace="special:plainroot-debug-$project_slug-$$"
fi
resolve_session_preparation workspace
if ((session_plan_only)); then
  host_window_action=""
  if [[ -n "$DEVICE_PROFILE" ]]; then
    host_window_action="float-and-resize"
  elif [[ -n "$SPECIAL_WORKSPACE" ]]; then
    host_window_action="special-workspace"
  fi
  session_plan nested "$session_daemon_selection" \
    "$(session_command_path "${DEBUG_APP_COMMAND[0]:-}")" "$(session_command_path "$HYPRLAND_BIN")" \
    monitor_count "$MONITOR_COUNT" profile "$DEVICE_PROFILE" orientation "${DEVICE_ORIENTATION:-}" \
    native_size "$DEVICE_SIZE" logical_size "${DEVICE_RENDERED_WIDTH:+${DEVICE_RENDERED_WIDTH}x${DEVICE_RENDERED_HEIGHT}}" \
    host_workspace "${host_workspace:-${SPECIAL_WORKSPACE:+special:$SPECIAL_WORKSPACE}}" \
    host_window_action "$host_window_action" special_workspace "$SPECIAL_WORKSPACE"
  exit
fi
enforce_session_preparation
if [[ -n "$DEVICE_PROFILE$host_workspace$SPECIAL_WORKSPACE" ]]; then
  if [[ -z "$HOST_HYPRLAND_INSTANCE_SIGNATURE" ]]; then
    printf 'error: device profiles and workspace placement require a Hyprland host session\n' >&2
    exit 1
  fi
  if ! HOST_HYPRCTL_BIN="$(command -v hyprctl)" || ! command -v python3 >/dev/null 2>&1; then
    printf 'error: host window placement requires hyprctl and python3\n' >&2
    exit 1
  fi
fi
APPEARANCE_BIN="${PLAINROOT_APPEARANCE_BIN:-$BUILD_ROOT/plainroot-appearance/plainroot-appearance}"
EDITOR_BIN="${PLAINROOT_EDITOR_BIN:-$CONSUMERS_BUILD_ROOT/plainroot-editor/plainroot-editor}"
CALCULATOR_BIN="${PLAINROOT_CALCULATOR_BIN:-$CONSUMERS_BUILD_ROOT/plainroot-calculator/plainroot-calculator}"
SYSTEM_MONITOR_BIN="${PLAINROOT_SYSTEM_MONITOR_BIN:-$BUILD_ROOT/plainroot-system-monitor/plainroot-system-monitor}"
SETTINGSD_BIN="${PLAINROOT_SETTINGSD_BIN:-$BUILD_ROOT/plainroot-settingsd/plainroot-settingsd}"
HOST_RUNTIME_DIR="${XDG_RUNTIME_DIR:-}"
PARENT_WAYLAND_DISPLAY="${WAYLAND_DISPLAY:-}"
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

for command_name in dbus-run-session dbus-update-activation-environment gdbus hyprctl python3 wezterm; do
  if ! command -v "$command_name" >/dev/null 2>&1; then
    printf 'error: %s is required for an isolated debug session\n' "$command_name" >&2
    exit 1
  fi
done
if ((prepare_workspace && !session_existing_only)); then
  update_repos="$(plainroot_shared_script "$ROOT_DIR" bin/update-repos-if-requested)"
  "$update_repos" "$ROOT_DIR"
  "$ROOT_DIR/scripts/workspace.sh" build-if-needed
fi
if ((${#DEBUG_APP_COMMAND[@]})); then
  consumer="$(session_command_path "${DEBUG_APP_COMMAND[0]}")"
  if [[ ! -f "$consumer" || ! -x "$consumer" ]]; then
    printf 'error: consumer executable not found: %s\n' "${DEBUG_APP_COMMAND[0]}" >&2
    exit 1
  fi
  DEBUG_APP_COMMAND[0]=$consumer
fi
if [[ ! -x "$APPEARANCE_BIN" ]]; then
  printf 'error: build-tree plainroot-appearance not found: %s\nRun `just build` first.\n' \
    "$APPEARANCE_BIN" >&2
  exit 1
fi

# Consumer apps are optional in the Desktop build. Their bindings are omitted
# until the independent Consumers root has built each executable.
[[ -x "$EDITOR_BIN" ]] || EDITOR_BIN=""
[[ -x "$CALCULATOR_BIN" ]] || CALCULATOR_BIN=""
if [[ ! -x "$SYSTEM_MONITOR_BIN" ]]; then
  printf 'error: build-tree plainroot-system-monitor not found: %s\nRun `just build` first.\n' \
    "$SYSTEM_MONITOR_BIN" >&2
  exit 1
fi
# Nested clients use the configured workspace libraries even when launched
# from a staged shell. Resolve shaders alongside the selected Vulkan library.
use_workspace_libraries "$BUILD_ROOT"
consumer_library_dirs=()
for candidate in "$CONSUMERS_BUILD_ROOT"/plainroot-*; do
  [[ -f "$candidate/meson-private/coredata.dat" ]] && consumer_library_dirs+=("$candidate")
done
if ((${#consumer_library_dirs[@]})); then
  consumer_library_path="$(IFS=:; printf '%s' "${consumer_library_dirs[*]}")"
  export LD_LIBRARY_PATH="$consumer_library_path${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
fi
export PLAINROOT_WALLPAPERD_BIN="$WALLPAPERD_BIN"
export PLAINROOT_APPEARANCE_BIN="$APPEARANCE_BIN"
export PLAINROOT_EDITOR_BIN="$EDITOR_BIN"
export PLAINROOT_CALCULATOR_BIN="$CALCULATOR_BIN"
export PLAINROOT_DESKTOP_ROOT="$ROOT_DIR"
export PLAINROOT_CONSUMERS_ROOT="$CONSUMERS_ROOT"
export PLAINROOT_CONSUMERS_BUILD_ROOT="$CONSUMERS_BUILD_ROOT"
export PLAINROOT_SYSTEM_MONITOR_BIN="$SYSTEM_MONITOR_BIN"
export PLAINROOT_DEBUG_PIPEWIRE_RUNTIME_DIR="$HOST_RUNTIME_DIR"
export PLAINROOT_WALLPAPERD_INSTANCE_ID="plainroot-debug"
export PLAINROOT_DEBUG_MONITOR_COUNT="$MONITOR_COUNT"
export PLAINROOT_DEBUG_MONITOR_SETUP="$ROOT_DIR/scripts/debug-session-monitors.sh"
export PLAINROOT_DEBUG_MONITOR_SCALE="$DEBUG_MONITOR_SCALE"
export PLAINROOT_DEBUG_MONITOR_TRANSFORM="$DEVICE_TRANSFORM"
export PLAINROOT_DEBUG_EXIT_SESSION_ON_APP_EXIT="$EXIT_SESSION_ON_APP_EXIT"

begin_session_result nested "" "$BUILD_ROOT" ""
ISOLATION_ROOT="$PLAINROOT_SESSION_ARTIFACT_DIR"
DEBUG_RUNTIME_DIR=""

cleanup() {
  local status=$? log_path
  if [[ -n "$DEBUG_RUNTIME_DIR" ]]; then
    for log_path in "$DEBUG_RUNTIME_DIR"/hypr/*/hyprland.log; do
      if [[ -f "$log_path" ]]; then
        if cp -- "$log_path" "$ISOLATION_ROOT/hyprland.log"; then
          printf 'Hyprland log saved: %s/hyprland.log\n' "$ISOLATION_ROOT"
        fi
        break
      fi
    done
    rm -rf -- "$DEBUG_RUNTIME_DIR"
  fi
  finish_session_result "$status"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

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
  exit 1
fi

# Nested clients share one gettext search directory. Meson writes each
# consumer's catalog beside its executable in the uninstalled build tree.
if [[ -z ${PLAINROOT_I18N_LOCALE_DIR:-} ]]; then
  catalog_dirs=("$BUILD_ROOT"/*/po "$CONSUMERS_BUILD_ROOT"/*/po "$API_BUILD_ROOT"/*/po)
  if ((${#DEBUG_APP_COMMAND[@]})); then
    catalog_dirs+=("$(dirname -- "${DEBUG_APP_COMMAND[0]}")/po")
  fi
  for catalog_dir in "${catalog_dirs[@]}"; do
    for catalog in "$catalog_dir"/*/LC_MESSAGES/*.mo; do
      [[ -f "$catalog" ]] || continue
      relative_catalog=${catalog#"$catalog_dir/"}
      destination="$DEBUG_RUNTIME_DIR/locale/$relative_catalog"
      mkdir -p -- "${destination%/*}"
      ln -sf -- "$catalog" "$destination"
    done
  done
  if [[ -d "$DEBUG_RUNTIME_DIR/locale" ]]; then
    export PLAINROOT_I18N_LOCALE_DIR="$DEBUG_RUNTIME_DIR/locale"
  fi
fi

write_disabled_session_activations "$DEBUG_RUNTIME_DIR/disabled-services"

cat > "$DEBUG_RUNTIME_DIR/dbus-session.conf" <<EOF
<busconfig>
  <type>session</type>
  <listen>unix:dir=$DEBUG_RUNTIME_DIR</listen>
  <auth>EXTERNAL</auth>
  <!-- Permit normal D-Bus activation inside this private session bus. -->
  <servicedir>$DEBUG_RUNTIME_DIR/disabled-services</servicedir>
  <standard_session_servicedirs/>
  <policy context="default">
    <allow send_destination="*" eavesdrop="true"/>
    <allow eavesdrop="true"/>
    <allow own="*"/>
  </policy>
</busconfig>
EOF

export XDG_RUNTIME_DIR="$DEBUG_RUNTIME_DIR"
export PLAINROOT_DEBUG_SESSION_RUNTIME_DIR="$DEBUG_RUNTIME_DIR"
export XDG_CONFIG_HOME="$ISOLATION_ROOT/config"
export XDG_DATA_HOME="$ISOLATION_ROOT/data"
export XDG_CACHE_HOME="$ISOLATION_ROOT/cache"
export XDG_STATE_HOME="$ISOLATION_ROOT/state"
if [[ -n "$agent_project" ]]; then
  install -d -m 700 "$ISOLATION_ROOT/home"
  export HOME="$ISOLATION_ROOT/home"
fi
export GSETTINGS_BACKEND=memory
export HYPRLAND_NO_SD_VARS=1
export HYPRLAND_NO_SD_TARGET=1
export HYPRLAND_NO_SD_NOTIFY=1
# libseat 0.9.1 rejects unknown explicit backends. Aquamarine then skips its
# optional DRM/session backend, leaving this compositor nested on Wayland only.
export LIBSEAT_BACKEND=none
# Aquamarine connects to this host socket as its nested display backend. The
# compositor then publishes its own Wayland socket inside DEBUG_RUNTIME_DIR.
unset WAYLAND_SOCKET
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
printf 'Selected debug daemons: %s\n' "$PLAINROOT_DEBUG_DAEMONS"
printf 'Debug daemon logs: %s\n' "$ISOLATION_ROOT"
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

if [[ -n "$host_workspace" ]]; then
  printf 'Host workspace: %s\n' "$host_workspace"
fi
NESTED_HYPRLAND_PID_FILE="$DEBUG_RUNTIME_DIR/nested-hyprland.pid"
run_debug_session() {
  dbus-run-session --config-file="$DEBUG_RUNTIME_DIR/dbus-session.conf" -- \
    "$ROOT_DIR/scripts/debug-session-inner.sh" \
    "$BUILD_ROOT" "$ISOLATION_ROOT" "$SETTINGSD_BIN" "$WALLPAPERD_BIN" \
    "$HYPRLAND_BIN" "$ROOT_DIR/config/hyprland-debug.lua" "$NESTED_HYPRLAND_PID_FILE" \
    "$host_workspace" "$HOST_RUNTIME_DIR" "$HOST_HYPRLAND_INSTANCE_SIGNATURE" "$DEVICE_WIDTH" "$DEVICE_HEIGHT"
}

if [[ -z "$host_workspace" && -n "$DEVICE_PROFILE$SPECIAL_WORKSPACE" ]]; then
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
        "$HOST_RUNTIME_DIR" "$HOST_HYPRLAND_INSTANCE_SIGNATURE" "$HOST_HYPRCTL_BIN" \
        "$SPECIAL_WORKSPACE"; then
    if [[ "$nested_hyprland_pid" =~ ^[0-9]+$ ]]; then
      kill "$nested_hyprland_pid" 2>/dev/null || true
      # Let the supervising shell reap Hyprland and stop settingsd and D-Bus
      # before the EXIT trap removes DEBUG_RUNTIME_DIR. Killing this wrapper
      # directly can orphan the compositor while its Wayland socket is starting.
    else
      kill "$DEBUG_SESSION_PID" 2>/dev/null || true
    fi
    wait "$DEBUG_SESSION_PID" 2>/dev/null || true
    printf 'error: could not place the nested Hyprland window\n' >&2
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
