#!/usr/bin/env bash
set -Eeuo pipefail

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
BUILD_ROOT="${1:-${PLAINROOT_BUILD_ROOT:-$ROOT_DIR/build}}"
STAGE_ROOT="${2:-${PLAINROOT_STAGE_ROOT:-$ROOT_DIR/.stage}}"
if [[ "$BUILD_ROOT" != /* ]]; then
  BUILD_ROOT="$ROOT_DIR/$BUILD_ROOT"
fi
if [[ "$STAGE_ROOT" != /* ]]; then
  STAGE_ROOT="$ROOT_DIR/$STAGE_ROOT"
fi

if [[ ! -d "$BUILD_ROOT" ]]; then
  printf 'error: build directory does not exist: %s\n' "$BUILD_ROOT" >&2
  exit 1
fi
if ! command -v ldd >/dev/null 2>&1; then
  printf 'error: ldd is required for the no-GIO runtime check\n' >&2
  exit 1
fi

runtime_dirs=()
while IFS= read -r -d '' project_dir; do
  runtime_dirs+=("$project_dir")
done < <(find "$BUILD_ROOT" -mindepth 1 -maxdepth 1 -type d -name 'plainroot-*' -print0)
runtime_library_path="$(IFS=:; printf '%s' "${runtime_dirs[*]}")"

targets=()
add_target() {
  local candidate="$1"
  if [[ -f "$candidate" && ! -L "$candidate" ]]; then
    targets+=("$candidate")
  fi
}

for candidate in "$BUILD_ROOT/plainroot-net"/libplainroot-net.so.*; do
  add_target "$candidate"
done
for candidate in \
  "$BUILD_ROOT/plainroot-storage"/libplainroot-storage.so.* \
  "$BUILD_ROOT/plainroot-storage"/libplainroot-storage-client.so.* \
  "$BUILD_ROOT/plainroot-storage"/libplainroot-storage-network-client.so.*; do
  add_target "$candidate"
done
for candidate in \
  "$BUILD_ROOT/plainroot-ui"/libplainroot-ui.so.* \
  "$BUILD_ROOT/plainroot-ui-mdviewer"/libplainroot-ui-mdviewer.so.* \
  "$BUILD_ROOT/plainroot-toolkit"/libplainroot-toolkit.so.* \
  "$BUILD_ROOT/plainroot-toolkit"/libplainroot-toolkit-lua.so.*; do
  add_target "$candidate"
done
for target in \
  "$BUILD_ROOT/plainroot-storage/plainroot-storage-inspect" \
  "$BUILD_ROOT/plainroot-storaged/plainroot-storaged" \
  "$BUILD_ROOT/plainroot-storaged/plainroot-networkd" \
  "$BUILD_ROOT/plainroot-filechooser/plainroot-filechooser-portal" \
  "$BUILD_ROOT/plainroot-filechooser/plainroot-filechooser-browser" \
  "$BUILD_ROOT/plainroot-cli/plainroot-ctl" \
  "$BUILD_ROOT/plainroot-appearance/plainroot-appearance" \
  "$BUILD_ROOT/plainroot-toolkit/plainroot-toolkit-showcase" \
  "$BUILD_ROOT/plainroot-editor/plainroot-editor"; do
  add_target "$target"
done

if ((${#targets[@]} != 17)); then
  printf 'error: expected 17 network, storage, UI, toolkit, Editor, FileChooser, appearance, and CLI runtime targets under %s; found %d\n' \
    "$BUILD_ROOT" "${#targets[@]}" >&2
  exit 1
fi

failed=0
for target in "${targets[@]}"; do
  printf 'Checking runtime closure: %s\n' "${target#"$BUILD_ROOT"/}"
  if ! output="$(LD_LIBRARY_PATH="$runtime_library_path${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}" ldd "$target" 2>&1)"; then
    printf '%s\n' "$output" >&2
    failed=1
    continue
  fi
  if grep -Eiq 'libgio-2\.0|libjson-glib|not found' <<<"$output"; then
    printf 'error: forbidden or unresolved runtime dependency in %s:\n%s\n' \
      "${target#"$BUILD_ROOT"/}" "$output" >&2
    failed=1
  fi
done

if ((failed)); then
  exit 1
fi

printf 'No GIO, json-glib, or unresolved runtime dependencies found in %d targets.\n' \
  "${#targets[@]}"

metadata_count=0
for metadata_root in "$BUILD_ROOT" "$STAGE_ROOT"; do
  [[ -d "$metadata_root" ]] || continue
  while IFS= read -r -d '' metadata_file; do
    metadata_count=$((metadata_count + 1))
    if grep -Eiq 'gio-2\.0|json-glib' "$metadata_file"; then
      printf 'error: forbidden dependency in pkg-config metadata %s:\n' \
        "${metadata_file#"$metadata_root"/}" >&2
      grep -Ein 'gio-2\.0|json-glib' "$metadata_file" >&2
      failed=1
    fi
  done < <(find "$metadata_root" -type f -name 'plainroot-*.pc' -print0)
done

if ((metadata_count == 0)); then
  printf 'error: no Plainroot pkg-config metadata found under build or stage roots\n' >&2
  exit 1
fi

if ((failed)); then
  exit 1
fi

printf 'No GIO or json-glib requirements found in %d Plainroot pkg-config files.\n' \
  "$metadata_count"
