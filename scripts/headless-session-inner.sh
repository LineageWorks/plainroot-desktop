#!/usr/bin/env bash
set -Eeuo pipefail

if (($# < 7)); then
  printf 'error: internal headless-session runner arguments are incomplete\n' >&2
  exit 2
fi

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
source "$ROOT_DIR/scripts/staged-program.sh"
source "$ROOT_DIR/scripts/session-daemons.sh"

RUNTIME_DIR=$1
RUN_DIR=$2
HYPRLAND_BIN=$3
HYPRCTL_BIN=$4
MONITOR_COUNT=$5
MONITOR_MODE=$6
shift 6
APP_COMMAND=("$@")
HYPRLAND_PID=""
session_daemon_selection=$PLAINROOT_HEADLESS_DAEMONS
session_root=$RUNTIME_DIR
daemon_log_dir="$RUN_DIR"
session_settingsd_log="$RUN_DIR/settingsd.log"
session_daemon_pids=()
configure_session_daemon_binaries staged "$PLAINROOT_STAGED_PREFIX"
session_daemon_bin[settingsd]="${PLAINROOT_SETTINGSD_BIN:-${session_daemon_bin[settingsd]}}"
export PLAINROOT_WALLPAPERD_INSTANCE_ID=headless

cleanup_session() {
  local status=$?
  trap - EXIT
  trap '' INT TERM
  stop_session_daemons
  if [[ -n "$HYPRLAND_PID" ]] && kill -0 "$HYPRLAND_PID" 2>/dev/null; then
    kill -TERM "$HYPRLAND_PID" 2>/dev/null || true
    wait "$HYPRLAND_PID" 2>/dev/null || true
  fi
  exit "$status"
}
trap cleanup_session EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

"$HYPRLAND_BIN" --config "$RUN_DIR/hyprland.lua" >"$RUN_DIR/hyprland.log" 2>&1 &
HYPRLAND_PID=$!
WAYLAND_DISPLAY=""
HYPRLAND_INSTANCE_SIGNATURE=""
MONITOR_TOTAL=0

for _ in {1..100}; do
  if ! kill -0 "$HYPRLAND_PID" 2>/dev/null; then
    printf 'error: headless Hyprland exited during startup\n' >&2
    if grep -R -F -q 'Cannot open backend: no allocator available' \
        "$RUN_DIR/cache/hyprland" 2>/dev/null; then
      cat >&2 <<'EOF'
The crash report shows that this Hyprland/Aquamarine build cannot start its
headless backend without a DRM buffer allocator. This runner intentionally
does not open a host seat or DRM device, so no application was launched.
Use a compositor build with allocator-free headless output support or an
isolated virtual DRM device before retrying this profile.
EOF
    fi
    tail -n 80 "$RUN_DIR/hyprland.log" >&2 || true
    exit 1
  fi
  for socket in "$RUNTIME_DIR"/wayland-*; do
    [[ -S "$socket" ]] && { WAYLAND_DISPLAY="${socket##*/}"; break; }
  done
  for instance in "$RUNTIME_DIR"/hypr/*; do
    [[ -d "$instance" ]] && { HYPRLAND_INSTANCE_SIGNATURE="${instance##*/}"; break; }
  done
  if [[ -n "$WAYLAND_DISPLAY" && -n "$HYPRLAND_INSTANCE_SIGNATURE" ]]; then
    export WAYLAND_DISPLAY HYPRLAND_INSTANCE_SIGNATURE
    if "$HYPRCTL_BIN" -j monitors >"$RUN_DIR/monitors.json" 2>/dev/null; then
      MONITOR_TOTAL="$(python3 - "$RUN_DIR/monitors.json" <<'PY'
import json
import sys
try:
    monitors = json.load(open(sys.argv[1], encoding="utf-8"))
except (OSError, json.JSONDecodeError):
    raise SystemExit(1)
if not isinstance(monitors, list):
    raise SystemExit(1)
print(len(monitors))
PY
      )" || MONITOR_TOTAL=0
      ((MONITOR_TOTAL > 0)) && break
    fi
  fi
  sleep 0.1
done

if [[ -z "$WAYLAND_DISPLAY" || -z "$HYPRLAND_INSTANCE_SIGNATURE" ]] ||
    ((MONITOR_TOTAL < 1)); then
  printf 'error: headless Hyprland did not publish a Wayland socket and output\n' >&2
  tail -n 100 "$RUN_DIR/hyprland.log" >&2 || true
  exit 1
fi

# Refuse to run if Aquamarine opened a DRM node despite the explicit headless
# configuration. This protects the host display session from accidental reuse.
for fd in "/proc/$HYPRLAND_PID"/fd/*; do
  [[ -e "$fd" ]] || continue
  target="$(readlink -- "$fd" 2>/dev/null || true)"
  case "$target" in
    /dev/dri/card*|/dev/dri/renderD*)
      printf 'error: headless compositor opened a DRM node: %s\n' "$target" >&2
      exit 1
      ;;
  esac
done

FIRST_MONITOR="$(python3 - "$RUN_DIR/monitors.json" <<'PY'
import json
import sys
monitors = json.load(open(sys.argv[1], encoding="utf-8"))
if not monitors or not monitors[0].get("name"):
    raise SystemExit("error: headless monitor has no reported name")
print(monitors[0]["name"])
PY
)"
"$HYPRCTL_BIN" keyword monitor "$FIRST_MONITOR,$MONITOR_MODE,0x0,1" \
  >>"$RUN_DIR/hyprland.log" 2>&1
for ((index=2; index<=MONITOR_COUNT; ++index)); do
  name="plainroot-headless-$index"
  "$HYPRCTL_BIN" output create headless "$name" >>"$RUN_DIR/hyprland.log" 2>&1
  "$HYPRCTL_BIN" keyword monitor "$name,$MONITOR_MODE,auto,1" >>"$RUN_DIR/hyprland.log" 2>&1
done
"$HYPRCTL_BIN" -j monitors >"$RUN_DIR/monitors.json"
MONITOR_TOTAL="$(python3 - "$RUN_DIR/monitors.json" <<'PY'
import json
import sys
print(len(json.load(open(sys.argv[1], encoding="utf-8"))))
PY
)"
if ((MONITOR_TOTAL < MONITOR_COUNT)); then
  printf 'error: requested %s headless outputs but Hyprland reports %s\n' \
    "$MONITOR_COUNT" "$MONITOR_TOTAL" >&2
  exit 1
fi

printf 'wayland_display=%s\nhyprland_instance=%s\n' \
  "$WAYLAND_DISPLAY" "$HYPRLAND_INSTANCE_SIGNATURE" >>"$RUN_DIR/session.txt"
python3 - "$RUN_DIR/monitors.json" <<'PY'
import json
import sys
for monitor in json.load(open(sys.argv[1], encoding="utf-8")):
    print("Headless output: {name} {width}x{height}".format(
        name=monitor.get("name", "unknown"),
        width=monitor.get("width", 0), height=monitor.get("height", 0)))
PY

start_optional_session_daemon settingsd "${session_daemon_bin[settingsd]}"
start_selected_session_daemons
report_session_ready "$RUNTIME_DIR" "$WAYLAND_DISPLAY"

set +e
"${APP_COMMAND[@]}" 2>&1 | tee "$RUN_DIR/application.log"
APP_STATUS=${PIPESTATUS[0]}
set -e
exit "$APP_STATUS"
