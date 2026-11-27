#!/usr/bin/env bash

check_staged_libraries() {
  local executable=$1 magic='' output line library_path staged_prefix
  LC_ALL=C read -r -N 4 magic < "$executable" || true
  [[ "$magic" == $'\x7fELF' ]] || return 0

  if ! output="$(LC_ALL=C ldd -- "$executable" 2>&1)"; then
    if [[ "$output" == *'not a dynamic executable'* || "$output" == *'statically linked'* ]]; then
      return 0
    fi
    printf 'error: could not inspect dependencies for %s\n%s\n' "$executable" "$output" >&2
    return 1
  fi

  staged_prefix="$(realpath -- "$PLAINROOT_STAGED_PREFIX")"
  while IFS= read -r line; do
    [[ "$line" =~ ^[[:space:]]*libplainroot-[^[:space:]]+[[:space:]]+\=\>[[:space:]]+(.+)$ ]] || continue
    library_path=${BASH_REMATCH[1]}
    library_path=${library_path% \(0x*\)}
    if [[ "$library_path" != /* ]] ||
        ! library_path="$(realpath -e -- "$library_path")" ||
        [[ "$library_path" != "$staged_prefix/"* ]]; then
      printf 'error: %s needs a Plainroot library outside the staged prefix:\n%s\nRun just stage first.\n' \
        "$executable" "$line" >&2
      return 1
    fi
  done <<< "$output"
}

resolve_staged_program() {
  local workspace_root=$1 program=$2 staged_prefix=$3
  case "$program" in
    /*) printf '%s\n' "$program" ;;
    */*) printf '%s/%s\n' "$workspace_root" "${program#./}" ;;
    plainroot-*) printf '%s/bin/%s\n' "$staged_prefix" "$program" ;;
    *) PATH="$staged_prefix/bin:$PATH" type -P -- "$program" ;;
  esac
}

prepare_staged_program() {
  local workspace_root=$1 requested=$2 program
  shift 2

  if ! program="$(resolve_staged_program "$workspace_root" "$requested" "$PLAINROOT_STAGED_PREFIX")"; then
    printf 'error: program is not on the staged or host PATH: %s\n' "$requested" >&2
    return 127
  fi
  if [[ ! -f "$program" || ! -x "$program" ]]; then
    printf 'error: executable not found: %s\n' "$program" >&2
    return 127
  fi
  check_staged_libraries "$program" || return

  staged_command=("$program")
  if [[ "${program##*/}" != plainroot-panel ]]; then
    staged_command+=("$@")
    return 0
  fi

  case "${1:-}" in
    --focus|-h|--help)
      staged_command+=("$@")
      return 0
      ;;
  esac

  local has_config=false panel_config
  while (($#)); do
    case "$1" in
      --config)
        has_config=true
        staged_command+=("$1")
        shift
        if (($#)); then
          staged_command+=("$1")
          shift
        fi
        ;;
      --config=*)
        has_config=true
        staged_command+=(--config "${1#*=}")
        shift
        ;;
      *)
        staged_command+=("$1")
        shift
        ;;
    esac
  done

  if [[ "$has_config" == false ]]; then
    panel_config="${PLAINROOT_PANEL_CONFIG:-$PLAINROOT_STAGE_ROOT/etc/plainroot/panels.lua}"
    [[ "$panel_config" == /* ]] || panel_config="$workspace_root/$panel_config"
    if [[ ! -f "$panel_config" ]]; then
      printf 'error: staged panel config is missing: %s\nRun just stage first.\n' "$panel_config" >&2
      return 1
    fi
    printf '==> Using panel config: %s\n' "$panel_config"
    staged_command+=(--config "$panel_config")
  fi
}
