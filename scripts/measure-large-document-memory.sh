#!/usr/bin/env bash
set -Eeuo pipefail

if (($# < 4)); then
  printf 'Usage: %s OUTPUT_DIR SAMPLES EDITOR FIXTURE...\n' "${0##*/}" >&2
  exit 2
fi

output_dir=$1
samples=$2
editor=$3
shift 3
fixtures=("$@")
settle_seconds=${PLAINROOT_MEMORY_SETTLE_SECONDS:-2}
capacity_keys=(
  total_capacity_bytes
  path_string_capacity_bytes
  sparse_index_capacity_bytes
  inserted_text_capacity_bytes
  piece_descriptor_capacity_bytes
  history_capacity_bytes
  viewport_line_storage_capacity_bytes
  viewport_line_text_capacity_bytes
  viewport_text_capacity_bytes
  pending_edit_text_capacity_bytes
)

if [[ -z "${HYPRLAND_INSTANCE_SIGNATURE:-}" || -z "${WAYLAND_DISPLAY:-}" ]]; then
  printf 'error: run this measurement inside the isolated nested debug session\n' >&2
  exit 2
fi
if [[ ! "$samples" =~ ^[1-9][0-9]*$ ]]; then
  printf 'error: sample count must be a positive integer\n' >&2
  exit 2
fi
if [[ ! "$settle_seconds" =~ ^[0-9]+([.][0-9]+)?$ ]]; then
  printf 'error: settle interval must be a non-negative number of seconds\n' >&2
  exit 2
fi
if [[ ! -x "$editor" ]]; then
  printf 'error: editor executable not found: %s\n' "$editor" >&2
  exit 2
fi
for fixture in "${fixtures[@]}"; do
  if [[ ! -f "$fixture" ]]; then
    printf 'error: fixture not found: %s\n' "$fixture" >&2
    exit 2
  fi
done

mkdir -p "$output_dir"
if [[ -e "$output_dir/samples.tsv" ]]; then
  printf 'error: refusing to overwrite existing measurements: %s/samples.tsv\n' \
    "$output_dir" >&2
  exit 2
fi
if [[ -e "$output_dir/profile-notes.txt" || -e "$output_dir/summary.txt" ]]; then
  printf 'error: refusing to overwrite existing measurement metadata in %s\n' \
    "$output_dir" >&2
  exit 2
fi

export PLAINROOT_EDITOR_LARGE_DOCUMENTS=1
export PLAINROOT_EDITOR_LARGE_DOCUMENT_PROFILE=1
printf '%s\n' \
  $'kind\tfixture\tsample\trss_kib\tpss_kib\tprivate_kib\tvmhwm_kib\tindex_ms\tfirst_view_ms\tsource_bytes\ttracked_total_bytes\tpath_string_capacity_bytes\tsparse_index_capacity_bytes\tinserted_text_capacity_bytes\tpiece_descriptor_capacity_bytes\thistory_capacity_bytes\tviewport_line_storage_capacity_bytes\tviewport_line_text_capacity_bytes\tviewport_text_capacity_bytes\tpending_edit_text_capacity_bytes' \
  > "$output_dir/samples.tsv"
active_pid=''
baseline_fixture=''

cleanup() {
  if [[ -n "$active_pid" ]]; then
    kill -TERM "$active_pid" 2>/dev/null || true
    wait "$active_pid" 2>/dev/null || true
  fi
  if [[ -n "$baseline_fixture" ]]; then
    rm -f -- "$baseline_fixture"
  fi
}
trap cleanup EXIT

capture_memory() {
  local pid=$1
  local status_file="/proc/$pid/status"
  local rollup_file="/proc/$pid/smaps_rollup"
  local rss pss private_clean private_dirty vmhwm
  if [[ ! -r "$status_file" || ! -r "$rollup_file" ]]; then
    printf 'error: process memory snapshot unavailable for PID %s\n' "$pid" >&2
    return 1
  fi
  rss=$(awk '$1 == "Rss:" { print $2; exit }' "$rollup_file")
  pss=$(awk '$1 == "Pss:" { print $2; exit }' "$rollup_file")
  private_clean=$(awk '$1 == "Private_Clean:" { print $2; exit }' "$rollup_file")
  private_dirty=$(awk '$1 == "Private_Dirty:" { print $2; exit }' "$rollup_file")
  vmhwm=$(awk '$1 == "VmHWM:" { print $2; exit }' "$status_file")
  if [[ ! "$rss" =~ ^[0-9]+$ || ! "$pss" =~ ^[0-9]+$ ||
        ! "$private_clean" =~ ^[0-9]+$ || ! "$private_dirty" =~ ^[0-9]+$ ||
        ! "$vmhwm" =~ ^[0-9]+$ ]]; then
    printf 'error: incomplete smaps_rollup/status snapshot for PID %s\n' "$pid" >&2
    return 1
  fi
  printf '%s\t%s\t%s\t%s' "$rss" "$pss" \
    "$((private_clean + private_dirty))" "$vmhwm"
}

profile_value() {
  local key=$1
  local line=$2
  sed -n "s/.*${key}=\\([0-9][0-9]*\\).*/\\1/p" <<<"$line"
}

stop_editor() {
  local pid=$1
  kill -TERM "$pid" 2>/dev/null || true
  local status=0
  wait "$pid" || status=$?
  if ((status != 0 && status != 143 && status != 137)); then
    printf 'error: editor exited unexpectedly (PID %s, status %s)\n' \
      "$pid" "$status" >&2
    return 1
  fi
}

measure_empty_document() {
  local sample=$1
  local log="$output_dir/empty-document-$sample.log"
  local pid
  "$editor" "$baseline_fixture" >"$log" 2>&1 &
  pid=$!
  active_pid=$pid
  sleep "$settle_seconds"
  if ! kill -0 "$pid" 2>/dev/null; then
    cat "$log" >&2
    printf 'error: editor exited before empty-document memory capture\n' >&2
    return 1
  fi
  local memory
  memory=$(capture_memory "$pid")
  printf 'baseline\tempty-document\t%s\t%s' "$sample" "$memory" \
    >> "$output_dir/samples.tsv"
  for _ in {1..13}; do
    printf '\t0' >> "$output_dir/samples.tsv"
  done
  printf '\n' >> "$output_dir/samples.tsv"
  stop_editor "$pid"
  active_pid=''
}

measure_fixture() {
  local fixture=$1
  local sample=$2
  local name=${fixture##*/}
  local log="$output_dir/${name}-${sample}.log"
  local pid profile_line first_view_line memory_line attempt memory elapsed
  local first_view_elapsed source_bytes success
  local capacity_fields=()

  "$editor" "$fixture" >"$log" 2>&1 &
  pid=$!
  active_pid=$pid
  profile_line=''
  for attempt in {1..6000}; do
    profile_line=$(rg -m 1 'op=open-to-index-complete' "$log" || true)
    if [[ -n "$profile_line" ]]; then
      break
    fi
    if ! kill -0 "$pid" 2>/dev/null ||
       [[ "$(awk '{print $3}' "/proc/$pid/stat" 2>/dev/null || true)" == Z ]]; then
      cat "$log" >&2
      wait "$pid" 2>/dev/null || true
      active_pid=''
      printf 'error: editor exited before indexing completed for %s sample %s\n' \
        "$name" "$sample" >&2
      return 1
    fi
    sleep 0.025
  done
  if [[ -z "$profile_line" ]]; then
    kill -TERM "$pid" 2>/dev/null || true
    wait "$pid" 2>/dev/null || true
    active_pid=''
    cat "$log" >&2
    printf 'error: indexing did not complete for %s sample %s\n' \
      "$name" "$sample" >&2
    return 1
  fi

  success=$(sed -n 's/.* success=\([01]\).*/\1/p' <<<"$profile_line")
  if [[ "$success" != 1 ]]; then
    cat "$log" >&2
    kill -TERM "$pid" 2>/dev/null || true
    wait "$pid" 2>/dev/null || true
    active_pid=''
    printf 'error: indexing failed for %s sample %s\n' "$name" "$sample" >&2
    return 1
  fi
  elapsed=$(sed -n 's/.* elapsed_ms=\([0-9.]*\).*/\1/p' <<<"$profile_line")
  first_view_line=$(rg -m 1 'op=open-to-first-viewport-sync' "$log" || true)
  first_view_elapsed=$(sed -n 's/.* elapsed_ms=\([0-9.]*\).*/\1/p' \
    <<<"$first_view_line")
  source_bytes=$(sed -n 's/.* source_bytes=\([0-9]*\).*/\1/p' <<<"$profile_line")
  memory_line=''
  for attempt in {1..100}; do
    memory_line=$(rg -m 1 'op=retained-memory' "$log" || true)
    if [[ -n "$memory_line" ]]; then
      break
    fi
    sleep 0.01
  done
  if [[ ! "$elapsed" =~ ^[0-9]+([.][0-9]+)?$ ||
        ! "$first_view_elapsed" =~ ^[0-9]+([.][0-9]+)?$ ||
        ! "$source_bytes" =~ ^[0-9]+$ || -z "$memory_line" ]]; then
    printf 'error: incomplete open profile: index=%s viewport=%s memory=%s\n' \
      "$profile_line" "$first_view_line" "$memory_line" >&2
    kill -TERM "$pid" 2>/dev/null || true
    wait "$pid" 2>/dev/null || true
    active_pid=''
    return 1
  fi
  for key in "${capacity_keys[@]}"; do
    local value
    value=$(profile_value "$key" "$memory_line")
    if [[ ! "$value" =~ ^[0-9]+$ ]]; then
      printf 'error: malformed retained-memory profile field %s: %s\n' \
        "$key" "$memory_line" >&2
      kill -TERM "$pid" 2>/dev/null || true
      wait "$pid" 2>/dev/null || true
      active_pid=''
      return 1
    fi
    capacity_fields+=("$value")
  done

  sleep "$settle_seconds"
  memory=$(capture_memory "$pid")
  printf 'document\t%s\t%s\t%s\t%s\t%s\t%s' \
    "$name" "$sample" "$memory" "$elapsed" "$first_view_elapsed" \
    "$source_bytes" >> "$output_dir/samples.tsv"
  for value in "${capacity_fields[@]}"; do
    printf '\t%s' "$value" >> "$output_dir/samples.tsv"
  done
  printf '\n' >> "$output_dir/samples.tsv"
  stop_editor "$pid"
  active_pid=''
  printf 'sample %s %s: %s\n' "$name" "$sample" "$profile_line"
}

baseline_fixture=$(mktemp "$output_dir/.empty-document.XXXXXX")
printf 'baseline=opened empty regular file\nsettle_seconds=%s\n' \
  "$settle_seconds" > "$output_dir/profile-notes.txt"
printf 'sample_order=alternates empty-document-first and fixture-first per sample\n' \
  >> "$output_dir/profile-notes.txt"
printf 'Measuring %s empty-document baselines (settle %s s)\n' \
  "$samples" "$settle_seconds"
for ((sample = 1; sample <= samples; ++sample)); do
  if ((sample % 2 == 1)); then
    measure_empty_document "$sample"
    for fixture in "${fixtures[@]}"; do
      measure_fixture "$fixture" "$sample"
    done
  else
    for fixture in "${fixtures[@]}"; do
      measure_fixture "$fixture" "$sample"
    done
    measure_empty_document "$sample"
  fi
done

python3 - "$output_dir/samples.tsv" "$output_dir/summary.txt" <<'PY'
import csv
import math
import pathlib
import sys

source = pathlib.Path(sys.argv[1])
target = pathlib.Path(sys.argv[2])
with source.open(newline="") as stream:
    rows = list(csv.DictReader(stream, delimiter="\t"))

def values(kind, fixture, key):
    convert = float if key in {"index_ms", "first_view_ms"} else int
    return sorted(convert(row[key]) for row in rows
                  if row["kind"] == kind and row["fixture"] == fixture)

def percentile(items, percent):
    rank = max(1, math.ceil(len(items) * percent / 100))
    return items[rank - 1]

def profile(items):
    return (f"p50={percentile(items, 50)} p95={percentile(items, 95)} "
            f"p99={percentile(items, 99)} max={max(items)}")

baseline_rows = [row for row in rows if row["kind"] == "baseline"]
baseline_private = sorted(int(row["private_kib"]) for row in baseline_rows)
baseline_pss = sorted(int(row["pss_kib"]) for row in baseline_rows)
baseline_by_sample = {int(row["sample"]): int(row["private_kib"])
                      for row in baseline_rows}
baseline_pss_by_sample = {int(row["sample"]): int(row["pss_kib"])
                          for row in baseline_rows}
baseline_hwm = values("baseline", "empty-document", "vmhwm_kib")
lines = [f"empty_document_baseline samples={len(baseline_private)} "
         f"private_kib {profile(baseline_private)} "
         f"pss_kib {profile(baseline_pss)} "
         f"vmhwm_kib {profile(baseline_hwm)}"]
for fixture in sorted({row["fixture"] for row in rows
                       if row["kind"] == "document"}):
    private = values("document", fixture, "private_kib")
    private_delta = sorted(
        int(row["private_kib"]) - baseline_by_sample[int(row["sample"])]
        for row in rows if row["kind"] == "document" and row["fixture"] == fixture)
    pss = values("document", fixture, "pss_kib")
    pss_delta = sorted(
        int(row["pss_kib"]) - baseline_pss_by_sample[int(row["sample"])]
        for row in rows if row["kind"] == "document" and row["fixture"] == fixture)
    hwm = values("document", fixture, "vmhwm_kib")
    index_ms = values("document", fixture, "index_ms")
    first_view_ms = values("document", fixture, "first_view_ms")
    lines.append(
        f"{fixture} samples={len(private)} "
        f"paired_private_delta_kib "
        f"{profile(private_delta)} paired_pss_delta_kib {profile(pss_delta)} "
        f"private_kib {profile(private)} pss_kib {profile(pss)} "
        f"vmhwm_kib {profile(hwm)} index_ms {profile(index_ms)} "
        f"first_view_ms {profile(first_view_ms)}")
    capacity_fields = (
        "tracked_total_bytes", "path_string_capacity_bytes",
        "sparse_index_capacity_bytes", "inserted_text_capacity_bytes",
        "piece_descriptor_capacity_bytes", "history_capacity_bytes",
        "viewport_line_storage_capacity_bytes",
        "viewport_line_text_capacity_bytes", "viewport_text_capacity_bytes",
        "pending_edit_text_capacity_bytes")
    lines.append(
        f"{fixture} retained-capacities " + " ".join(
            f"{key} {profile(values('document', fixture, key))}"
            for key in capacity_fields))
target.write_text("\n".join(lines) + "\n")
print(target.read_text(), end="")
PY
