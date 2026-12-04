#!/usr/bin/env bash

stage_outputs() (
  local stage_root staged_prefix staged_panel project art_root art_build_root art_stage_script
  stage_root="$(realpath -m -- "$STAGE_ROOT")"
  if [[ "$stage_root" == / || "$PREFIX" != /* || "$PREFIX" == / ||
        "$PREFIX" != "$(realpath -ms -- "$PREFIX")" ]]; then
    printf 'error: unsafe stage root or install prefix: %s (%s)\n' "$stage_root" "$PREFIX" >&2
    exit 2
  fi
  staged_prefix="$stage_root$PREFIX"
  staged_panel="$stage_root/etc/plainroot/panels.lua"
  if [[ "$staged_prefix" == "$stage_root/etc" ||
        "$staged_prefix" == "$stage_root/etc/plainroot" ||
        "$staged_prefix" == "$stage_root/etc/plainroot/"* ||
        "$staged_prefix" == "$ROOT_DIR" ||
        "$ROOT_DIR" == "$staged_prefix/"* || "$BUILD_ROOT" == "$staged_prefix" ||
        "$BUILD_ROOT" == "$staged_prefix/"* ||
        "$API_BUILD_ROOT" == "$staged_prefix" ||
        "$API_BUILD_ROOT" == "$staged_prefix/"* ||
        "$staged_prefix" != "$(realpath -m -- "$staged_prefix")" ||
        "$staged_panel" != "$(realpath -m -- "$staged_panel")" ]]; then
    printf 'error: stage paths overlap workspace files or follow a symlink: %s\n' "$staged_prefix" >&2
    exit 2
  fi

  mkdir -p -- "$stage_root"
  # Serialize refreshes. Keep the existing stage available while Meson installs.
  local stage_lock
  exec {stage_lock}>>"$stage_root/.refresh.lock"
  flock "$stage_lock"
  if [[ -e "$staged_prefix" &&
        ! -f "$staged_prefix/libexec/plainroot-open-host-uri" ]]; then
    printf 'error: refusing to replace a prefix without a Plainroot stage marker: %s\n' "$staged_prefix" >&2
    exit 1
  fi

  local install_root incoming_prefix previous_prefix publishing=0 committed=0
  install_root="$(mktemp -d "$stage_root/.refresh.XXXXXX")"
  incoming_prefix="$install_root/payload$PREFIX"
  previous_prefix="$install_root/previous-prefix"

  cleanup_stage_refresh() {
    if ((publishing && ! committed)); then
      if [[ ! -e "$incoming_prefix" && -e "$staged_prefix" ]] &&
          ! mv -T -- "$staged_prefix" "$incoming_prefix"; then
        printf 'error: stage recovery files kept at %s\n' "$install_root" >&2
        return
      fi
      if [[ -e "$previous_prefix" ]] && ! mv -T -- "$previous_prefix" "$staged_prefix"; then
        printf 'error: previous stage kept at %s\n' "$previous_prefix" >&2
        return
      fi
    fi
    rm -rf -- "$install_root"
  }
  trap cleanup_stage_refresh EXIT
  trap 'exit 130' INT
  trap 'exit 143' TERM

  for project in "${STAGE_PROJECTS[@]}"; do
    printf '\n==> Stage %s under %s\n' "$project" "$stage_root"
    if [[ -d "$API_BUILD_ROOT/$project" ]]; then
      meson install -C "$API_BUILD_ROOT/$project" --no-rebuild --destdir "$install_root/payload"
    else
      meson install -C "$BUILD_ROOT/$project" --no-rebuild --destdir "$install_root/payload"
    fi
  done
  art_root="${PLAINROOT_ART_ROOT:-$ROOT_DIR/../plainroot-art}"
  [[ "$art_root" == /* ]] || art_root="$ROOT_DIR/$art_root"
  art_root="$(realpath -m -- "$art_root")"
  if [[ -f "$art_root/meson.build" ]]; then
    art_stage_script="$(plainroot_shared_script "$ROOT_DIR" bin/stage-plainroot-art-icons)"
    art_build_root="${PLAINROOT_ART_BUILD_ROOT:-$BUILD_ROOT/plainroot-art}"
    [[ "$art_build_root" == /* ]] || art_build_root="$ROOT_DIR/$art_build_root"
    art_build_root="$(realpath -m -- "$art_build_root")"
    "$art_stage_script" "$art_root" "$art_build_root" "$install_root/payload" "$PREFIX" "$BUILD_TYPE"
  else
    printf '==> plainroot-art checkout not found; skipping optional staged icon themes (%s)\n' "$art_root"
  fi
  if [[ ! -x "$incoming_prefix/bin/plainroot-settingsd" ||
        ! -f "$install_root/payload/etc/plainroot/panels.lua" ]]; then
    printf 'error: stage payload is incomplete for %s; rebuild with the requested prefix\n' "$PREFIX" >&2
    exit 1
  fi
  install -D -m 755 "$ROOT_DIR/scripts/host-uri-opener.sh" \
    "$incoming_prefix/libexec/plainroot-open-host-uri"

  mkdir -p -- "$(dirname -- "$staged_prefix")" "$(dirname -- "$staged_panel")"
  publishing=1
  if [[ -e "$staged_prefix" ]]; then
    mv -T -- "$staged_prefix" "$previous_prefix"
  fi
  mv -T -- "$incoming_prefix" "$staged_prefix"
  mv -T -- "$install_root/payload/etc/plainroot/panels.lua" "$staged_panel"
  committed=1
)
