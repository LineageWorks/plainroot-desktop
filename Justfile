set shell := ["bash", "-euo", "pipefail", "-c"]

# Locale selector for localized consumer apps. Defaults to English; use
# `just --set locale system run-showcase` to follow the session locale.
locale := "en"

[group("help")]
default:
    @just --list

# Build all pinned Meson projects against each other's uninstalled packages.
[group("build")]
build:
    ./scripts/workspace.sh build

# Build, then run each project's Meson test suite.
[group("tests")]
test:
    ./scripts/workspace.sh test

# Verify Plainroot selection and GTK FileChooser fallback using a private D-Bus session.
[group("tests")]
check-filechooser-portal-routing:
    ./plainroot-filechooser/tests/run_private_portal_routing_test.sh build/plainroot-filechooser/plainroot-filechooser-portal

# Verify staged portal installation routing and GTK fallback in a private D-Bus session.
[group("tests")]
check-filechooser-installed-routing:
    ./plainroot-filechooser/tests/run_installed_portal_routing_test.sh build/plainroot-filechooser

# Verify enabled and explicitly disabled portal install payloads.
[group("tests")]
check-filechooser-install:
    ./plainroot-filechooser/tests/run_portal_install_test.sh build/plainroot-filechooser

# Verify Storaged's boot-time FUSE device rule was installed into the stage.
[group("tests")]
check-storaged-stage-payload:
    ./plainroot-storaged/tests/run_stage_payload_test.sh .stage

# Install the built projects into .stage/usr without touching the system.
[group("staged")]
stage:
    ./scripts/workspace.sh stage

# Install settingsd with its D-Bus activation file and both systemd user units.
[group("host")]
install-services:
    test -f .stage/usr/share/dbus-1/services/org.plainroot.Settingsd.service || { echo "Run just stage first." >&2; exit 1; }
    test -f .stage/usr/share/systemd/user/plainroot-settingsd.service || { echo "Run just stage first." >&2; exit 1; }
    test -f .stage/usr/share/systemd/user/plainroot-wallpaperd.service || { echo "Run just stage first." >&2; exit 1; }
    test -x .stage/usr/bin/plainroot-settingsd || { echo "Run just stage first." >&2; exit 1; }
    sudo install -Dm755 .stage/usr/bin/plainroot-settingsd /usr/bin/plainroot-settingsd
    sudo install -Dm644 .stage/usr/share/dbus-1/services/org.plainroot.Settingsd.service /usr/share/dbus-1/services/org.plainroot.Settingsd.service
    sudo install -Dm644 .stage/usr/share/systemd/user/plainroot-settingsd.service /usr/share/systemd/user/plainroot-settingsd.service
    sudo install -Dm644 .stage/usr/share/systemd/user/plainroot-wallpaperd.service /usr/share/systemd/user/plainroot-wallpaperd.service
    systemctl --user daemon-reload

# Reload the user systemd manager after service files change.
[group("host")]
reload-services:
    systemctl --user daemon-reload

# Build if needed, then start isolated nested Hyprland with wallpaperd.
[group("debug")]
debug-session *args: _prepare-run
    ./scripts/debug-session.sh {{args}}

# Run a consumer in a private headless Hyprland session with staged libraries.
[group("debug")]
headless-session *args:
    ./scripts/run-staged.sh ./scripts/headless-session.sh {{args}}

# Measure first presented large-document viewport frames in a nested session.
[group("debug")]
measure-large-document-first-view fixture runs="30" open_mode="deferred" profile_dir="": _prepare-run
    XDG_STATE_HOME="$PWD/build/large-document-measurements/first-view-debug-session-state" \
    PLAINROOT_FIRST_VIEW_OPEN_MODE={{quote(open_mode)}} \
        ./scripts/debug-session.sh -- \
        ./plainroot-editor/scripts/profile-large-document-first-view.sh \
        {{quote(fixture)}} {{quote(runs)}} {{quote(profile_dir)}}

# Exercise long-line editing with Unicode shaping and clusters crossing window edges.
# The opt-in exit flag closes only the nested session launched by this recipe.
[group("benchmarks")]
measure-large-line-unicode runs="30" size_mib="16" profile_dir="": _prepare-run
    #!/usr/bin/env bash
    set -Eeuo pipefail
    profile_dir={{quote(profile_dir)}}
    expected_runs={{quote(runs)}}
    if [[ -z "$profile_dir" ]]; then
        profile_dir="build/large-document-measurements/line-unicode-$(date -u +%Y%m%dT%H%M%SZ)"
    fi
    if [[ "$profile_dir" != /* ]]; then
        profile_dir="$PWD/$profile_dir"
    fi
    state_home="$profile_dir/debug-session-state"
    mkdir -p -- "$profile_dir" "$state_home"
    profile_status=0
    PLAINROOT_LINE_WINDOW_PROFILE_DIR="$profile_dir" \
    PLAINROOT_LINE_WINDOW_PROFILE_RUNS={{quote(runs)}} \
    PLAINROOT_LINE_WINDOW_PROFILE_MIB={{quote(size_mib)}} \
    PLAINROOT_LINE_WINDOW_PROFILE_MIXED_SCRIPT=1 \
    PLAINROOT_LINE_WINDOW_PROFILE_UNICODE_STRESS=1 \
    PLAINROOT_LINE_WINDOW_PROFILE_REQUIRE_SOURCE_BIDI=1 \
    PLAINROOT_LINE_WINDOW_PROFILE_REQUIRE_PRESENTATIONS=1 \
    PLAINROOT_LINE_WINDOW_PROFILE_WAIT_FOR_INDEX=1 \
    PLAINROOT_LINE_WINDOW_PROFILE_MEMORY_BASELINE=1 \
    PLAINROOT_DEBUG_EXIT_SESSION_ON_APP_EXIT=1 \
    XDG_STATE_HOME="$state_home" \
        ./scripts/debug-session.sh -- \
        ./plainroot-editor/scripts/profile-large-line-windows.sh || profile_status=$?
    session_root="$state_home/plainroot/desktop/debug-session"
    for log_name in consumer.log session.log hyprland.log wallpaperd.log; do
        if [[ -f "$session_root/$log_name" ]]; then
            cp -- "$session_root/$log_name" "$profile_dir/debug-$log_name"
        fi
    done
    if ((profile_status != 0)) || \
        [[ ! -f "$profile_dir/debug-consumer.log" ]] || \
        ! grep -Fq "profile=large-line-window runs=$expected_runs " \
            "$profile_dir/debug-consumer.log" || \
        ! grep -Fq 'mixed_script=1 unicode_stress=1' \
            "$profile_dir/debug-consumer.log" || \
        ! grep -Fq 'boundary_splits_combining_cluster=1' \
            "$profile_dir/fixture-profile.txt"; then
        echo "error: Unicode long-line profile did not pass; status=$profile_status; inspect $profile_dir" >&2
        exit 1
    fi

# Exercise both long-line seek and caret placement through the nested compositor.
# This sends virtual pointer input only to the private debug session.
[group("benchmarks")]
measure-large-line-compositor-pointer runs="30" size_mib="16" profile_dir="" pointer_drag="0": _prepare-run
    #!/usr/bin/env bash
    set -Eeuo pipefail
    profile_dir={{quote(profile_dir)}}
    expected_runs={{quote(runs)}}
    pointer_drag={{quote(pointer_drag)}}
    if [[ "$pointer_drag" != 0 && "$pointer_drag" != 1 ]]; then
        echo "error: pointer_drag must be 0 or 1" >&2
        exit 2
    fi
    if [[ -z "$profile_dir" ]]; then
        profile_kind="pointer"
        if [[ "$pointer_drag" == 1 ]]; then
            profile_kind="pointer-drag"
        fi
        profile_dir="build/large-document-measurements/line-compositor-$profile_kind-$(date -u +%Y%m%dT%H%M%SZ)"
    fi
    if [[ "$profile_dir" != /* ]]; then
        profile_dir="$PWD/$profile_dir"
    fi
    state_home="$profile_dir/debug-session-state"
    mkdir -p -- "$profile_dir" "$state_home"
    profile_status=0
    PLAINROOT_LINE_WINDOW_PROFILE_DIR="$profile_dir" \
    PLAINROOT_LINE_WINDOW_PROFILE_RUNS={{quote(runs)}} \
    PLAINROOT_LINE_WINDOW_PROFILE_MIB={{quote(size_mib)}} \
    PLAINROOT_LINE_WINDOW_PROFILE_MIXED_SCRIPT=1 \
    PLAINROOT_LINE_WINDOW_PROFILE_UNICODE_STRESS=1 \
    PLAINROOT_LINE_WINDOW_PROFILE_REQUIRE_SOURCE_BIDI=1 \
    PLAINROOT_LINE_WINDOW_PROFILE_REQUIRE_PRESENTATIONS=1 \
    PLAINROOT_LINE_WINDOW_PROFILE_WAIT_FOR_INDEX=1 \
    PLAINROOT_LINE_WINDOW_PROFILE_SEEK=1 \
    PLAINROOT_LINE_WINDOW_PROFILE_SEEK_INPUT=compositor \
    PLAINROOT_LINE_WINDOW_PROFILE_SEEK_CARET_INPUT=compositor \
    PLAINROOT_LINE_WINDOW_PROFILE_POINTER_DRAG="$pointer_drag" \
    PLAINROOT_LINE_WINDOW_PROFILE_MEMORY_BASELINE=1 \
    PLAINROOT_EDITOR_PROFILE_LAUNCHER="$PWD/plainroot-editor/scripts/profile-large-document-compositor-pointer-driver.sh" \
    PLAINROOT_DEBUG_EXIT_SESSION_ON_APP_EXIT=1 \
    XDG_STATE_HOME="$state_home" \
        ./scripts/debug-session.sh -- \
        ./plainroot-editor/scripts/profile-large-line-windows.sh || profile_status=$?
    session_root="$state_home/plainroot/desktop/debug-session"
    for log_name in consumer.log session.log hyprland.log wallpaperd.log; do
        if [[ -f "$session_root/$log_name" ]]; then
            cp -- "$session_root/$log_name" "$profile_dir/debug-$log_name"
        fi
    done
    if ((profile_status != 0)) || \
        [[ ! -f "$profile_dir/debug-consumer.log" ]] || \
        ! grep -Fq "profile=large-line-window runs=$expected_runs " \
            "$profile_dir/debug-consumer.log" || \
        ! grep -Fq 'slider_seek_input=compositor' \
            "$profile_dir/debug-consumer.log" || \
        ! grep -Fq 'text_area_pointer_input=compositor' \
            "$profile_dir/debug-consumer.log" || \
        ! grep -Fq "compositor_slider_seek_to_presented_ms samples=$expected_runs " \
            "$profile_dir/debug-consumer.log" || \
        ! grep -Fq "compositor_pointer_action_to_presented_ms samples=$expected_runs " \
            "$profile_dir/debug-consumer.log"; then
        echo "error: compositor pointer long-line profile did not pass; status=$profile_status; inspect $profile_dir" >&2
        exit 1
    fi
    if [[ "$pointer_drag" == 1 ]] && {
        ! grep -Fq 'pointer_drag=1' "$profile_dir/debug-consumer.log" ||
        ! grep -Fq "compositor_pointer_drag_to_presented_ms samples=$expected_runs " \
            "$profile_dir/debug-consumer.log";
    }; then
        echo "error: compositor pointer drag profile did not pass; inspect $profile_dir" >&2
        exit 1
    fi

[group("benchmarks")]
measure-large-line-compositor-pointer-drag runs="1" size_mib="16" profile_dir="":
    #!/usr/bin/env bash
    set -Eeuo pipefail
    profile_dir={{quote(profile_dir)}}
    if [[ -z "$profile_dir" ]]; then
        profile_dir="build/large-document-measurements/line-compositor-pointer-drag-$(date -u +%Y%m%dT%H%M%SZ)"
    fi
    exec just measure-large-line-compositor-pointer \
        {{quote(runs)}} {{quote(size_mib)}} "$profile_dir" 1

# Measure the first editable window while a large mixed-script line is indexing.
# Pass `true` as the final argument to keep the initial window available while
# indexing, then require source-bidi refinement and input to overlap the rest
# of the document index after the long paragraph's boundary is known and the
# editor refreshes its provisional viewport with that exact paragraph bound.
# The opt-in exit flag closes only the nested session launched by this recipe.
[group("benchmarks")]
measure-large-line-early-index runs="30" size_mib="256" profile_dir="" source_bidi_during_index="false": _prepare-run
    #!/usr/bin/env bash
    set -Eeuo pipefail
    profile_dir={{quote(profile_dir)}}
    expected_runs={{quote(runs)}}
    source_bidi_during_index=0
    case {{quote(source_bidi_during_index)}} in
        false) ;;
        true) source_bidi_during_index=1 ;;
        *) echo "error: source_bidi_during_index must be true or false" >&2; exit 2 ;;
    esac
    if [[ -z "$profile_dir" ]]; then
        profile_dir="build/large-document-measurements/line-early-index-$(date -u +%Y%m%dT%H%M%SZ)"
    fi
    if [[ "$profile_dir" != /* ]]; then
        profile_dir="$PWD/$profile_dir"
    fi
    state_home="$profile_dir/debug-session-state"
    mkdir -p -- "$profile_dir" "$state_home"
    profile_status=0
    PLAINROOT_LINE_WINDOW_PROFILE_DIR="$profile_dir" \
    PLAINROOT_LINE_WINDOW_PROFILE_RUNS={{quote(runs)}} \
    PLAINROOT_LINE_WINDOW_PROFILE_MIB={{quote(size_mib)}} \
    PLAINROOT_LINE_WINDOW_PROFILE_MIXED_SCRIPT=1 \
    PLAINROOT_LINE_WINDOW_PROFILE_UNICODE_STRESS=1 \
    PLAINROOT_LINE_WINDOW_PROFILE_REQUIRE_SOURCE_BIDI="$source_bidi_during_index" \
    PLAINROOT_LINE_WINDOW_PROFILE_SOURCE_BIDI_DURING_INDEX="$source_bidi_during_index" \
    PLAINROOT_LINE_WINDOW_REQUIRE_EARLY_INDEX=1 \
    PLAINROOT_LINE_WINDOW_PROFILE_REQUIRE_PRESENTATIONS=1 \
    PLAINROOT_LINE_WINDOW_PROFILE_MEMORY_BASELINE=1 \
    PLAINROOT_DEBUG_EXIT_SESSION_ON_APP_EXIT=1 \
    XDG_STATE_HOME="$state_home" \
        ./scripts/debug-session.sh -- \
        ./plainroot-editor/scripts/profile-large-line-windows.sh || profile_status=$?
    session_root="$state_home/plainroot/desktop/debug-session"
    for log_name in consumer.log session.log hyprland.log wallpaperd.log; do
        if [[ -f "$session_root/$log_name" ]]; then
            cp -- "$session_root/$log_name" "$profile_dir/debug-$log_name"
        fi
    done
    if ((profile_status != 0)) || \
        [[ ! -f "$profile_dir/debug-consumer.log" ]] || \
        ! grep -Fq "profile=large-line-window runs=$expected_runs " \
            "$profile_dir/debug-consumer.log" || \
        ! grep -Fq \
            "first_window_requests_during_indexing=$expected_runs/$expected_runs" \
            "$profile_dir/debug-consumer.log" || \
        ! grep -Fq 'boundary_splits_combining_cluster=1' \
            "$profile_dir/fixture-profile.txt"; then
        echo "error: early-index long-line profile did not pass; status=$profile_status; inspect $profile_dir" >&2
        exit 1
    fi
    if [[ "$source_bidi_during_index" == 1 ]]; then
        for ((run = 1; run <= expected_runs; run++)); do
            run_log="$profile_dir/runs/run-$run.log"
            if ! rg -q 'step=input-during-bidi success=1 .*index_complete=0 .*source_bidi_pending=1' "$run_log"; then
                echo "error: source-bidi refinement did not overlap line indexing in run $run; inspect $run_log" >&2
                exit 1
            fi
        done
    fi

# Verify clipboard Copy/Cut, Cut failure preservation, consumer cancellation,
# and owner replacement with an independent Wayland client.
[group("benchmarks")]
measure-large-document-clipboard mode fixture profile_dir="": _prepare-run
    #!/usr/bin/env bash
    set -Eeuo pipefail
    mode={{quote(mode)}}
    profile_dir={{quote(profile_dir)}}
    expected_result=exact-match
    if [[ "$mode" == cut-failure ]]; then
        expected_result=cut-failure-preserved
    fi
    if [[ -z "$profile_dir" ]]; then
        profile_dir="build/large-document-measurements/clipboard-$mode-$(date -u +%Y%m%dT%H%M%SZ)"
    fi
    XDG_STATE_HOME="$PWD/build/large-document-measurements/clipboard-debug-session-state" \
        ./scripts/debug-session.sh -- \
        ./plainroot-editor/scripts/profile-large-document-clipboard.sh \
        {{quote(mode)}} {{quote(fixture)}} "$profile_dir"
    if [[ ! -f "$profile_dir/summary.txt" ]] || \
        ! grep -Fxq "result=$expected_result" "$profile_dir/summary.txt"; then
        echo "error: clipboard profile did not complete successfully; inspect $profile_dir and the isolated session log" >&2
        exit 1
    fi

# Exercise a real Wayland clipboard paste into an indexed large document.
[group("benchmarks")]
measure-large-document-paste fixture paste_bytes="4096" profile_dir="" mode="replace-all": _prepare-run
    #!/usr/bin/env bash
    set -Eeuo pipefail
    profile_dir={{quote(profile_dir)}}
    if [[ -z "$profile_dir" ]]; then
        profile_dir="build/large-document-measurements/clipboard-paste-$(date -u +%Y%m%dT%H%M%SZ)"
    fi
    if [[ "$profile_dir" != /* ]]; then
        profile_dir="$PWD/$profile_dir"
    fi
    state_home="${profile_dir%/}.session-state"
    mkdir -p -- "$state_home"
    PLAINROOT_DEBUG_SKIP_WALLPAPERD=1 XDG_STATE_HOME="$state_home" ./scripts/debug-session.sh -- \
        ./plainroot-editor/scripts/profile-large-document-paste.sh \
        {{quote(fixture)}} {{quote(paste_bytes)}} "$profile_dir" {{quote(mode)}}
    if [[ ! -f "$profile_dir/summary.txt" ]] || \
        ! grep -Fxq 'result=exact-clipboard-paste' "$profile_dir/summary.txt"; then
        echo "error: clipboard paste profile did not complete; inspect $profile_dir and the isolated session log" >&2
        exit 1
    fi

# Repeat a real Wayland clipboard paste profile in fresh app-only Hyprland sessions.
[group("benchmarks")]
measure-large-document-paste-repeat fixture paste_bytes="1048576" runs="30" profile_dir="" mode="append-eof": _prepare-run
    ./scripts/repeat-large-document-paste-profile.sh \
        {{quote(fixture)}} {{quote(paste_bytes)}} {{quote(runs)}} \
        {{quote(profile_dir)}} {{quote(mode)}}

# Repeat the first-content profile on a private headless output.
# Software-renderer timings are diagnostic, not supported-hardware acceptance data.
[group("benchmarks")]
measure-large-document-first-view-headless fixture runs="30" open_mode="deferred" profile_dir="":
    #!/usr/bin/env bash
    set -euo pipefail
    output_dir="{{profile_dir}}"
    if [[ -z "$output_dir" ]]; then
        output_dir="$HOME/plainroot-debug-data/large-document-first-view-headless-$(date -u +%Y%m%dT%H%M%SZ)"
    fi
    PLAINROOT_FIRST_VIEW_OPEN_MODE={{quote(open_mode)}} \
        ./scripts/run-staged.sh ./scripts/headless-session.sh -- \
        ./plainroot-editor/scripts/profile-large-document-first-view.sh \
        {{quote(fixture)}} {{quote(runs)}} "$output_dir"

# Preflight and repeat the large-document first-view matrix in isolated
# headless Hyprland, retaining fixtures, per-run logs, and a TSV summary.
[group("benchmarks")]
rerun-large-document-ui-headless *args:
    ./scripts/rerun-large-document-ui-headless.sh {{args}}

# Capture a still image from a monitor in the active debug session.
[group("debug")]
debug-screenshot monitor delay_seconds="0":
    #!/usr/bin/env bash
    set -euo pipefail
    delay_seconds="{{delay_seconds}}"
    if [[ ! "$delay_seconds" =~ ^[0-9]{1,9}([.][0-9]{1,3})?$ ]]; then
        echo "delay must be seconds, optionally with up to three decimal places" >&2
        exit 2
    fi
    sleep "$delay_seconds"
    mkdir -p "$HOME/plainroot-debug-data"
    grim -o "{{monitor}}" "$HOME/plainroot-debug-data/screenshot-{{monitor}}-$(date +%Y%m%d-%H%M%S).png"

# Record a monitor in the active debug session; press Ctrl+C to stop.
[group("debug")]
debug-record monitor:
    mkdir -p "$HOME/plainroot-debug-data" && wf-recorder -o "{{monitor}}" -f "$HOME/plainroot-debug-data/recording-{{monitor}}-$(date +%Y%m%d-%H%M%S).mp4"

# Prepare the uninstalled workspace dependencies before launching a build-tree
# executable. Set PLAINROOT_REBUILD=0 to reuse the current build.
_prepare-run:
    ./scripts/update-repos-if-requested.sh
    ./scripts/workspace.sh build-if-needed

# Run an application executable from the workspace build tree.
[group("apps")]
run-about *args: _prepare-run
    ./scripts/run-localized.sh {{quote(locale)}} "$PWD/build/plainroot-about/po" ./build/plainroot-about/plainroot-about {{args}}

# Build the primary large-scale Lua UI consumer against workspace libraries.
[group("build")]
build-billiards:
    ./scripts/workspace.sh build-if-needed

# Run the billiards consumer with the shared locale selector.
[group("apps")]
run-billiards *args: build-billiards
    ./scripts/run-localized.sh {{quote(locale)}} "$PWD/build/plainroot-billiards/po" ./build/plainroot-billiards/plainroot-billiards {{args}}

# Build the calculator as part of the desktop workspace.
[group("build")]
build-calculator:
    ./scripts/update-repos-if-requested.sh
    ./scripts/workspace.sh build-if-needed

# Run the calculator with the shared locale selector.
[group("apps")]
run-calculator *args: build-calculator
    ./scripts/run-localized.sh {{quote(locale)}} "$PWD/build/plainroot-calculator/po" ./build/plainroot-calculator/plainroot-calculator {{args}}

# Build Plainroot Editor as part of the desktop workspace.
[group("build")]
build-editor:
    ./scripts/workspace.sh build-if-needed

# Profile large-document indexing, search/cancellation, viewport reads, edits,
# and rendering.
[group("benchmarks")]
measure-large-documents *args:
    ./scripts/measure-large-documents.sh {{args}}

# Measure empty-document and indexed-document memory in nested Hyprland.
[group("benchmarks")]
measure-large-document-memory *args:
    ./scripts/run-staged.sh ./scripts/debug-session.sh -- ./scripts/measure-large-document-memory.sh {{args}}

# Measure real-window large-document interaction latency and process memory.
[group("benchmarks")]
measure-large-document-interactions output_dir fixture actions="1000" edit_bytes="4096": _prepare-run
    #!/usr/bin/env bash
    set -euo pipefail
    shopt -s nullglob
    library_dirs=()
    for candidate in "$PWD"/build/plainroot-*; do
        if [[ -d "$candidate" ]]; then
            library_dirs+=("$candidate")
        fi
    done
    if ((${#library_dirs[@]} == 0)); then
        echo "error: workspace Plainroot libraries are missing; run just build first" >&2
        exit 1
    fi
    workspace_library_path="$(IFS=:; printf '%s' "${library_dirs[*]}")"
    export LD_LIBRARY_PATH="$workspace_library_path${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
    PLAINROOT_DEBUG_SKIP_WALLPAPERD=1 ./scripts/debug-session.sh -- \
        ./plainroot-editor/scripts/profile-large-document-interactions.sh \
        {{quote(output_dir)}} \
        ./build/plainroot-editor/plainroot-editor \
        {{quote(fixture)}} {{quote(actions)}} {{quote(edit_bytes)}}
    profile_status={{quote(output_dir)}}/profile-status.txt
    if [[ ! -f "$profile_status" ]] || ! grep -Fxq 'status=passed' "$profile_status"; then
        echo "error: large-document interaction profile did not complete successfully" >&2
        exit 1
    fi

# Run Plainroot Editor from the desktop build tree with the selected locale.
[group("apps")]
run-editor *args: _prepare-run
    ./scripts/run-localized.sh {{quote(locale)}} "$PWD/build/plainroot-editor/po" ./build/plainroot-editor/plainroot-editor {{args}}

# Run the FileChooser browser with current workspace build libraries.
[group("apps")]
run-filechooser *args: _prepare-run
    ./scripts/run-localized.sh {{quote(locale)}} "" ./build/plainroot-filechooser/plainroot-filechooser-browser {{args}}

[group("apps")]
run-appearance *args: _prepare-run
    ./scripts/run-localized.sh {{quote(locale)}} "$PWD/build/plainroot-appearance/po" ./build/plainroot-appearance/plainroot-appearance {{args}}

[group("apps")]
run-settingsd *args: _prepare-run
    ./build/plainroot-settingsd/plainroot-settingsd {{args}}

[group("apps")]
[positional-arguments]
run-notificationsd *args: _prepare-run
    ./scripts/run-localized.sh {{quote(locale)}} "$PWD/build/plainroot-notifications/po" ./build/plainroot-notifications/plainroot-notificationsd "$@"

[group("apps")]
[positional-arguments]
run-notify *args: _prepare-run
    ./scripts/run-localized.sh {{quote(locale)}} "$PWD/build/plainroot-notifications/po" ./build/plainroot-notifications/plainroot-notify "$@"

# Run the user-facing command-line client from the workspace build tree.
[group("apps")]
[positional-arguments]
run-ctl *args: _prepare-run
    ./scripts/run-localized.sh {{quote(locale)}} "$PWD/build/plainroot-cli/po" ./build/plainroot-cli/plainroot-ctl "$@"

# Run the optional agent-side memory client from its sibling checkout.
[group("tools")]
[positional-arguments]
memory *args:
    ./scripts/run-agent-memory.sh "$@"

[group("apps")]
run-wallpaperd *args: _prepare-run
    ./build/plainroot-wallpaperd/plainroot-wallpaperd {{args}}

[group("apps")]
run-visualizer-overlay *args: _prepare-run
    ./build/plainroot-plugins/plainroot-audio-visualizer-overlay {{args}}

[group("apps")]
run-pluginsd *args: _prepare-run
    ./scripts/run-localized.sh {{quote(locale)}} "$PWD/build/plainroot-plugins/po" ./build/plainroot-plugins/plainroot-pluginsd {{args}}

alias run-plugins := run-pluginsd

# Invoke the showcase from a terminal inside the debug Hyprland session.
[group("apps")]
run-showcase *args: _prepare-run
    ./scripts/run-localized.sh {{quote(locale)}} "$PWD/build/plainroot-toolkit/po" ./build/plainroot-toolkit/plainroot-toolkit-showcase {{args}}

# Run the standalone interactive graph example.
[group("apps")]
run-graph-demo *args: _prepare-run
    ./build/plainroot-toolkit/plainroot-toolkit-graph-demo {{args}}

# Run the standalone toolkit todo-list example.
[group("apps")]
run-todos *args: _prepare-run
    ./scripts/run-localized.sh {{quote(locale)}} "$PWD/build/plainroot-toolkit/examples/todos/po" ./build/plainroot-toolkit/examples/todos/plainroot-toolkit-todos {{args}}

# Run the standalone Lua-authored todo example with native host-owned state.
[group("apps")]
run-lua-todos *args: _prepare-run
    ./scripts/run-localized.sh {{quote(locale)}} "$PWD/build/plainroot-toolkit/examples/lua_todos/po" ./build/plainroot-toolkit/examples/lua_todos/plainroot-toolkit-lua-todos {{args}}

# Run the Lua-authored system monitor with the workspace libraries.
[group("apps")]
run-system-monitor *args: _prepare-run
    ./scripts/run-localized.sh {{quote(locale)}} "$PWD/build/plainroot-system-monitor/po" ./build/plainroot-system-monitor/plainroot-system-monitor {{args}}

# Run Plainroot RSS with the workspace libraries.
[group("apps")]
run-rss *args: _prepare-run
    ./scripts/run-localized.sh {{quote(locale)}} "$PWD/build/plainroot-rss/po" ./build/plainroot-rss/plainroot-rss {{args}}

# Run the top status bar with its optional monitor configuration.
[group("apps")]
run-panel *args: _prepare-run
    ./scripts/run-localized.sh {{quote(locale)}} "$PWD/build/plainroot-panel/po" ./build/plainroot-panel/plainroot-panel {{args}}

# Build and run the standalone audio visualizer test app with debug logs.
[group("tests")]
run-audio-visualizer-test *args: _prepare-run
    ./scripts/workspace.sh build-audio-visualizer-test
    ./build/plainroot-audio-visualizer-test/plainroot-audio-visualizer-test --debug {{args}}

# Keep the previous command name available.
alias audio-visualizer-test := run-audio-visualizer-test

# Run an individual existing test executable for focused debugging.
[group("tests")]
run-core-log-api-test *args: _prepare-run
    ./build/plainroot-core/plainroot-core-log-api-test {{args}}

[group("tests")]
run-core-log-concurrency-test *args: _prepare-run
    ./build/plainroot-core/plainroot-core-log-concurrency-test {{args}}

[group("tests")]
run-gfx-vulkan-polygon-mesh-tests *args: _prepare-run
    ./build/plainroot-gfx-vulkan/plainroot-gfx-vulkan-polygon-mesh-tests {{args}}

[group("tests")]
run-gfx-vulkan-shape-frame-tests *args: _prepare-run
    ./build/plainroot-gfx-vulkan/plainroot-gfx-vulkan-shape-frame-tests {{args}}

[group("tests")]
run-gfx-vulkan-shape-render-tests *args: _prepare-run
    ./build/plainroot-gfx-vulkan/plainroot-gfx-vulkan-shape-render-tests {{args}}

[group("tests")]
run-gfx-vulkan-solid-shape-tests *args: _prepare-run
    ./build/plainroot-gfx-vulkan/plainroot-gfx-vulkan-solid-shape-tests {{args}}

[group("tests")]
run-gfx-vulkan-text-tests *args: _prepare-run
    ./build/plainroot-gfx-vulkan/plainroot-gfx-vulkan-text-tests {{args}}

[group("tests")]
run-render-shape-command-tests *args: _prepare-run
    ./build/plainroot-render/plainroot-render-shape-command-tests {{args}}

[group("tests")]
run-settingsd-stale-client *args: _prepare-run
    ./build/plainroot-settingsd/stale-settings-client {{args}}

[group("tests")]
run-settingsd-test-settings *args: _prepare-run
    ./build/plainroot-settingsd/test-settings {{args}}

[group("tests")]
run-toolkit-shortcut-tests *args: _prepare-run
    ./build/plainroot-toolkit/plainroot-toolkit-shortcut-tests {{args}}

[group("tests")]
run-ui-dropdown-tests *args: _prepare-run
    ./build/plainroot-ui/plainroot-ui-dropdown-tests {{args}}

[group("tests")]
run-ui-input-handling-tests *args: _prepare-run
    ./build/plainroot-ui/plainroot-ui-input-handling-tests {{args}}

[group("tests")]
run-ui-layout-tests *args: _prepare-run
    ./build/plainroot-ui/plainroot-ui-layout-tests {{args}}

[group("tests")]
run-ui-rich-text-rtl-tests *args: _prepare-run
    ./build/plainroot-ui/plainroot-ui-rich-text-rtl-tests {{args}}

[group("tests")]
run-ui-views-tests *args: _prepare-run
    ./build/plainroot-ui/plainroot-ui-views-tests {{args}}

[group("tests")]
run-ui-widgets-tests *args: _prepare-run
    ./build/plainroot-ui/plainroot-ui-widgets-tests {{args}}

[group("tests")]
run-wallpaperd-config-tests *args: _prepare-run
    ./build/plainroot-wallpaperd/plainroot-wallpaperd-config-tests {{args}}

[group("tests")]
run-wallpaperd-layout-tests *args: _prepare-run
    ./build/plainroot-wallpaperd/plainroot-wallpaperd-layout-tests {{args}}

[group("tests")]
run-plugins-loader-tests *args: _prepare-run
    ./build/plainroot-plugins/plainroot-plugins-plugin-loader-tests {{args}}

alias run-wallpaperd-plugin-loader-tests := run-plugins-loader-tests

[group("tests")]
run-wallpaperd-scene-tests *args: _prepare-run
    ./build/plainroot-wallpaperd/plainroot-wallpaperd-scene-tests {{args}}

[group("tests")]
run-wallpaperd-ui-scene-tests *args: _prepare-run
    ./build/plainroot-wallpaperd/plainroot-wallpaperd-ui-scene-tests {{args}}

# Optionally update repositories and build; refresh the stage before running.
[group("staged")]
run-staged *args:
    ./scripts/run-staged.sh {{args}}

# Run a staged program with a private D-Bus session and staged settingsd.
[group("staged")]
run-staged-session *args:
    ./scripts/run-staged-session.sh {{args}}

# Open a shell that keeps the staged D-Bus/settingsd session alive.
[group("staged")]
staged-session:
    ./scripts/run-staged-session.sh bash

# Open Firefox with the persistent development profile on the staged session bus.
[group("staged")]
[positional-arguments]
run-staged-firefox *urls:
    ./scripts/run-staged-firefox.sh "$@"

# Open a private staged session with Plainroot selected for FileChooser tests.
[group("staged")]
staged-filechooser-session:
    PLAINROOT_STAGED_FILECHOOSER=1 ./scripts/run-staged-session.sh bash

# Launch the staged Editor directly with Plainroot FileChooser routing enabled.
[group("staged")]
staged-filechooser-editor *args:
    PLAINROOT_STAGED_FILECHOOSER=1 ./scripts/run-staged-session.sh plainroot-editor {{args}}

# Stop the staged session and its child processes from another terminal.
[group("staged")]
stop-staged-session:
    ./scripts/stop-staged-session.sh

# Update submodules to their configured branches; review and commit the pins.
[group("repos")]
update:
    git submodule update --remote --merge

# Show the pinned commits for every component and external source dependency.
[group("repos")]
status:
    git submodule status

# Push clean first-party project branches over HTTPS before publishing pins.
# Vendored third-party sources such as md4c are excluded from the push loop.
[group("repos")]
push:
    test -z "$(git status --porcelain)" || { echo "Commit or stash workspace changes before pushing." >&2; exit 1; }
    git submodule foreach --quiet 'case "$displaypath" in plainroot-*) if test -n "$(git status --porcelain)"; then echo "Commit or stash changes in $displaypath before pushing." >&2; exit 1; fi; if test -z "$(git branch --show-current)"; then echo "Detached HEAD in $displaypath; switch to a branch before pushing." >&2; exit 1; fi ;; esac'
    git submodule foreach --quiet 'case "$displaypath" in plainroot-*) echo "==> Pushing $displaypath"; git -c "url.https://github.com/.insteadOf=git@github.com:" push --set-upstream origin HEAD ;; esac'
    echo "==> Pushing plainroot-desktop"
    git -c "url.https://github.com/.insteadOf=git@github.com:" push --set-upstream origin HEAD
