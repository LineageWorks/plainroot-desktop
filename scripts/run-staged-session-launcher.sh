#!/usr/bin/env bash
set -Eeuo pipefail

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
if (($# == 0)); then
  printf 'Usage: %s PROGRAM [ARG ...]\n' "${0##*/}" >&2
  exit 2
fi
app=("$@")

settingsd_bin="$PLAINROOT_STAGED_PREFIX/bin/plainroot-settingsd"
if [[ ! -x "$settingsd_bin" ]]; then
  printf 'error: staged settingsd is missing: %s\nRun just stage first.\n' \
    "$settingsd_bin" >&2
  exit 1
fi

runtime_base="${XDG_RUNTIME_DIR:-${TMPDIR:-/tmp}}"
if [[ ! -d "$runtime_base" || ! -w "$runtime_base" ]]; then
  runtime_base="${TMPDIR:-/tmp}"
fi
session_root="$(mktemp -d "$runtime_base/pr.XXXXXX")"
chmod 700 "$session_root"
cleanup_session() {
  rm -rf -- "$session_root"
}
trap cleanup_session EXIT

cat > "$session_root/dbus-session.conf" <<EOF
<busconfig>
  <type>session</type>
  <listen>unix:dir=$session_root</listen>
  <auth>EXTERNAL</auth>
  <policy context="default">
    <allow send_destination="*" eavesdrop="true"/>
    <allow eavesdrop="true"/>
    <allow own="*"/>
  </policy>
</busconfig>
EOF

printf 'Starting staged session with settingsd: %s\n' "$settingsd_bin"
printf 'Temporary session data: %s (removed on exit)\n' "$session_root"
dbus-run-session --config-file="$session_root/dbus-session.conf" -- \
  "$ROOT_DIR/scripts/run-staged-session-child.sh" \
  "$session_root" "$settingsd_bin" "${app[@]}"
