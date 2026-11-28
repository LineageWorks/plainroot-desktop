set shell := ["bash", "-euo", "pipefail", "-c"]

# Locale selector for localized consumer apps. Defaults to English; use
# `just --set locale system run-showcase` to follow the session locale.
locale := "en"
shared_scripts := env_var_or_default("PLAINROOT_SCRIPTS_ROOT", "plainroot-scripts")

[group("help")]
default:
    @just --list

# Inspect tools and build, stage, and display prerequisites without changing them.
[group("help")]
[positional-arguments]
doctor *args:
    @./scripts/workspace-doctor.sh "$@"

# Build all pinned Meson projects against each other's uninstalled packages.
[group("build")]
build:
    ./scripts/workspace.sh build

# Build workspace applications, libraries, and test binaries.
[group("tests")]
build-tests:
    PLAINROOT_BUILD_TESTS=true ./scripts/workspace.sh build

# Prepare the workspace and run all project tests, then report each result.
[group("tests")]
test:
    ./scripts/workspace.sh test

# List tests in a configured project. Add --json for names and suites.
[group("tests")]
[positional-arguments]
test-list *args:
    @./scripts/run-workspace-meson-tests.sh --list "$@"

# Run all tests in one built project, or select tests by name. Reuses the build.
[group("tests")]
[positional-arguments]
test-project project *tests:
    @./scripts/run-workspace-meson-tests.sh "$@"

# Verify session planning, daemon failures, and scoped capture and stop.
[group("tests")]
check-session-workflows:
    python3 tests/session-workflows.py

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
[positional-arguments]
debug-session *args:
    @./scripts/debug-session.sh --prepare-workspace "$@"

# Run a consumer in a private headless Hyprland session with staged libraries.
[group("debug")]
[positional-arguments]
headless-session *args:
    @./scripts/headless-session.sh --prepare-stage "$@"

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
    ./scripts/profile-workspace-large-line.sh unicode {{quote(runs)}} {{quote(size_mib)}} {{quote(profile_dir)}}

# Exercise both long-line seek and caret placement through the nested compositor.
# This sends virtual pointer input only to the private debug session.
[group("benchmarks")]
measure-large-line-compositor-pointer runs="30" size_mib="16" profile_dir="" pointer_drag="0": _prepare-run
    ./scripts/profile-workspace-large-line.sh pointer {{quote(runs)}} {{quote(size_mib)}} {{quote(profile_dir)}} {{quote(pointer_drag)}}

[group("benchmarks")]
measure-large-line-compositor-pointer-drag runs="1" size_mib="16" profile_dir="": _prepare-run
    ./scripts/profile-workspace-large-line.sh pointer {{quote(runs)}} {{quote(size_mib)}} {{quote(profile_dir)}} 1

# Measure the first editable window while a large mixed-script line is indexing.
# Pass `true` as the final argument to keep the initial window available while
# indexing, then require source-bidi refinement and input to overlap the rest
# of the document index after the long paragraph's boundary is known and the
# editor refreshes its provisional viewport with that exact paragraph bound.
# The opt-in exit flag closes only the nested session launched by this recipe.
[group("benchmarks")]
measure-large-line-early-index runs="30" size_mib="256" profile_dir="" source_bidi_during_index="false": _prepare-run
    ./scripts/profile-workspace-large-line.sh early-index {{quote(runs)}} {{quote(size_mib)}} {{quote(profile_dir)}} {{quote(source_bidi_during_index)}}

# Verify clipboard Copy/Cut, Cut failure preservation, consumer cancellation,
# and owner replacement with an independent Wayland client.
[group("benchmarks")]
measure-large-document-clipboard mode fixture profile_dir="": _prepare-run
    ./scripts/profile-workspace-clipboard.sh copy {{quote(mode)}} {{quote(fixture)}} {{quote(profile_dir)}}

# Exercise a real Wayland clipboard paste into an indexed large document.
[group("benchmarks")]
measure-large-document-paste fixture paste_bytes="4096" profile_dir="" mode="replace-all": _prepare-run
    ./scripts/profile-workspace-clipboard.sh paste {{quote(fixture)}} {{quote(paste_bytes)}} {{quote(profile_dir)}} {{quote(mode)}}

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
    ./scripts/profile-workspace-first-view-headless.sh {{quote(fixture)}} {{quote(runs)}} {{quote(open_mode)}} {{quote(profile_dir)}}

# Preflight and repeat the large-document first-view matrix in isolated
# headless Hyprland, retaining fixtures, per-run logs, and a TSV summary.
[group("benchmarks")]
[positional-arguments]
rerun-large-document-ui-headless *args:
    ./scripts/rerun-large-document-ui-headless.sh "$@"

# List session runs or inspect one result. Pass --json for machine output.
[group("debug")]
[positional-arguments]
session-status *args:
    @python3 ./scripts/session-result.py status "$@"

# Print the log paths retained for a session.
[group("debug")]
[positional-arguments]
session-logs *args:
    @python3 ./scripts/session-result.py logs "$@"

# Stop the named session and its processes from another terminal.
[group("debug")]
session-stop run_id:
    @python3 ./scripts/session-result.py stop {{quote(run_id)}}

# Capture a still image from a monitor in an identified debug session.
[group("debug")]
[positional-arguments]
debug-screenshot *args:
    @./scripts/capture-debug-output.sh screenshot "$@"

# Record a monitor in an identified debug session. Press Ctrl+C to stop.
[group("debug")]
[positional-arguments]
debug-record *args:
    @./scripts/capture-debug-output.sh record "$@"

# Prepare the uninstalled workspace dependencies before launching a build-tree
# executable. Set PLAINROOT_REBUILD=0 to reuse the current build.
_prepare-run:
    {{quote(shared_scripts / "bin/update-repos-if-requested")}} .
    ./scripts/workspace.sh build-if-needed

# Prepare test executables for recipes that launch a test directly.
_prepare-test:
    {{quote(shared_scripts / "bin/update-repos-if-requested")}} .
    PLAINROOT_BUILD_TESTS=true ./scripts/workspace.sh build-if-needed

# Run an application executable from the workspace build tree.
[group("apps")]
[positional-arguments]
run-about *args: _prepare-run
    ./scripts/run-workspace.sh --locale {{quote(locale)}} "plainroot-about/po" plainroot-about/plainroot-about "$@"

# Build the primary large-scale Lua UI consumer against workspace libraries.
[group("build")]
build-billiards: _prepare-run

# Run the billiards consumer with the shared locale selector.
[group("apps")]
[positional-arguments]
run-billiards *args: build-billiards
    ./scripts/run-workspace.sh --locale {{quote(locale)}} "plainroot-billiards/po" plainroot-billiards/plainroot-billiards "$@"

# Build the calculator as part of the desktop workspace.
[group("build")]
build-calculator: _prepare-run

# Run the calculator with the shared locale selector.
[group("apps")]
[positional-arguments]
run-calculator *args: build-calculator
    ./scripts/run-workspace.sh --locale {{quote(locale)}} "plainroot-calculator/po" plainroot-calculator/plainroot-calculator "$@"

# Build Plainroot Editor as part of the desktop workspace.
[group("build")]
build-editor: _prepare-run

# Profile large-document indexing, search/cancellation, viewport reads, edits,
# and rendering.
[group("benchmarks")]
[positional-arguments]
measure-large-documents *args:
    ./scripts/measure-large-documents.sh "$@"

# Measure empty-document and indexed-document memory in nested Hyprland.
[group("benchmarks")]
[positional-arguments]
measure-large-document-memory *args:
    ./scripts/run-staged.sh ./scripts/debug-session.sh -- ./scripts/measure-large-document-memory.sh "$@"

# Measure real-window large-document interaction latency and process memory.
[group("benchmarks")]
measure-large-document-interactions output_dir fixture actions="1000" edit_bytes="4096": _prepare-run
    ./scripts/profile-workspace-document-interactions.sh {{quote(output_dir)}} {{quote(fixture)}} {{quote(actions)}} {{quote(edit_bytes)}}

# Run Plainroot Editor from the desktop build tree with the selected locale.
[group("apps")]
[positional-arguments]
run-editor *args: _prepare-run
    ./scripts/run-workspace.sh --locale {{quote(locale)}} "plainroot-editor/po" plainroot-editor/plainroot-editor "$@"

# Open the account's default shell in a Plainroot Terminal window.
[group("apps")]
run-terminal: _prepare-run
    ./scripts/run-workspace.sh --locale {{quote(locale)}} "plainroot-terminal/po" plainroot-terminal/plainroot-terminal

# Run the FileChooser browser with current workspace build libraries.
[group("apps")]
[positional-arguments]
run-filechooser *args: _prepare-run
    ./scripts/run-workspace.sh --locale {{quote(locale)}} "" plainroot-filechooser/plainroot-filechooser-browser "$@"

[group("apps")]
[positional-arguments]
run-appearance *args: _prepare-run
    ./scripts/run-workspace.sh --locale {{quote(locale)}} "plainroot-appearance/po" plainroot-appearance/plainroot-appearance "$@"

# Run Settingsd on the caller’s D-Bus session. Use staged-session for isolation.
[group("apps")]
[positional-arguments]
run-settingsd *args: _prepare-run
    ./scripts/run-workspace.sh plainroot-settingsd/plainroot-settingsd "$@"

# Run the notification daemon on the caller’s D-Bus session.
[group("apps")]
[positional-arguments]
run-notificationsd *args: _prepare-run
    ./scripts/run-workspace.sh --locale {{quote(locale)}} "plainroot-notifications/po" plainroot-notifications/plainroot-notificationsd "$@"

[group("apps")]
[positional-arguments]
run-notify *args: _prepare-run
    ./scripts/run-workspace.sh --locale {{quote(locale)}} "plainroot-notifications/po" plainroot-notifications/plainroot-notify "$@"

# Run the user-facing command-line client from the workspace build tree.
[group("apps")]
[positional-arguments]
run-ctl *args: _prepare-run
    ./scripts/run-workspace.sh --locale {{quote(locale)}} "plainroot-cli/po" plainroot-cli/plainroot-ctl "$@"

# Run the optional agent-side memory client from its sibling checkout.
[group("tools")]
[positional-arguments]
memory *args:
    ./scripts/run-agent-memory.sh "$@"

[group("apps")]
[positional-arguments]
run-wallpaperd *args: _prepare-run
    ./scripts/run-workspace.sh plainroot-wallpaperd/plainroot-wallpaperd "$@"

[group("apps")]
[positional-arguments]
run-visualizer-overlay *args: _prepare-run
    ./scripts/run-workspace.sh plainroot-plugins/plainroot-audio-visualizer-overlay "$@"

[group("apps")]
[positional-arguments]
run-pluginsd *args: _prepare-run
    ./scripts/run-workspace.sh --locale {{quote(locale)}} "plainroot-plugins/po" plainroot-plugins/plainroot-pluginsd "$@"

alias run-plugins := run-pluginsd

# Invoke the showcase from a terminal inside the debug Hyprland session.
[group("apps")]
[positional-arguments]
run-showcase *args: _prepare-run
    ./scripts/run-workspace.sh --locale {{quote(locale)}} "plainroot-toolkit/po" plainroot-toolkit/plainroot-toolkit-showcase "$@"

# Run the standalone interactive graph example.
[group("apps")]
[positional-arguments]
run-graph-demo *args: _prepare-run
    ./scripts/run-workspace.sh plainroot-toolkit/plainroot-toolkit-graph-demo "$@"

# Run the standalone toolkit todo-list example.
[group("apps")]
[positional-arguments]
run-todos *args: _prepare-run
    ./scripts/run-workspace.sh --locale {{quote(locale)}} "plainroot-toolkit/examples/todos/po" plainroot-toolkit/examples/todos/plainroot-toolkit-todos "$@"

# Run the standalone Lua-authored todo example with native host-owned state.
[group("apps")]
[positional-arguments]
run-lua-todos *args: _prepare-run
    ./scripts/run-workspace.sh --locale {{quote(locale)}} "plainroot-toolkit/examples/lua_todos/po" plainroot-toolkit/examples/lua_todos/plainroot-toolkit-lua-todos "$@"

# Run the Lua-authored system monitor with the workspace libraries.
[group("apps")]
[positional-arguments]
run-system-monitor *args: _prepare-run
    ./scripts/run-workspace.sh --locale {{quote(locale)}} "plainroot-system-monitor/po" plainroot-system-monitor/plainroot-system-monitor "$@"

# Run Plainroot RSS with the workspace libraries.
[group("apps")]
[positional-arguments]
run-rss *args: _prepare-run
    ./scripts/run-workspace.sh --locale {{quote(locale)}} "plainroot-rss/po" plainroot-rss/plainroot-rss "$@"

# Run the top status bar with its optional monitor configuration.
[group("apps")]
[positional-arguments]
run-panel *args: _prepare-run
    ./scripts/run-workspace.sh --locale {{quote(locale)}} "plainroot-panel/po" plainroot-panel/plainroot-panel "$@"

# Build and run the standalone audio visualizer test app with debug logs.
[group("tests")]
[positional-arguments]
run-audio-visualizer-test *args: _prepare-run
    ./scripts/workspace.sh build-audio-visualizer-test
    ./scripts/run-workspace.sh plainroot-audio-visualizer-test/plainroot-audio-visualizer-test --debug "$@"

# Keep the previous command name available.
alias audio-visualizer-test := run-audio-visualizer-test

# Run an individual existing test executable for focused debugging.
[group("tests")]
[positional-arguments]
run-core-log-api-test *args: _prepare-test
    ./scripts/run-workspace.sh plainroot-core/plainroot-core-log-api-test "$@"

[group("tests")]
[positional-arguments]
run-core-log-concurrency-test *args: _prepare-test
    ./scripts/run-workspace.sh plainroot-core/plainroot-core-log-concurrency-test "$@"

[group("tests")]
[positional-arguments]
run-gfx-vulkan-polygon-mesh-tests *args: _prepare-test
    ./scripts/run-workspace.sh plainroot-gfx-vulkan/plainroot-gfx-vulkan-polygon-mesh-tests "$@"

# Run all registered shape frame cases, or pass a case number for debugging.
[group("tests")]
[positional-arguments]
run-gfx-vulkan-shape-frame-tests *args: _prepare-test
    if (($#)); then ./scripts/run-workspace.sh plainroot-gfx-vulkan/plainroot-gfx-vulkan-shape-frame-tests "$@"; \
    else ./scripts/run-workspace-meson-tests.sh plainroot-gfx-vulkan 'Vulkan shape frame - *'; fi

[group("tests")]
[positional-arguments]
run-gfx-vulkan-shape-render-tests *args: _prepare-test
    ./scripts/run-workspace.sh plainroot-gfx-vulkan/plainroot-gfx-vulkan-shape-render-tests "$@"

[group("tests")]
[positional-arguments]
run-gfx-vulkan-solid-shape-tests *args: _prepare-test
    ./scripts/run-workspace.sh plainroot-gfx-vulkan/plainroot-gfx-vulkan-solid-shape-tests "$@"

[group("tests")]
[positional-arguments]
run-gfx-vulkan-text-tests *args: _prepare-test
    ./scripts/run-workspace.sh plainroot-gfx-vulkan/plainroot-gfx-vulkan-text-tests "$@"

[group("tests")]
[positional-arguments]
run-render-shape-command-tests *args: _prepare-test
    ./scripts/run-workspace.sh plainroot-render/plainroot-render-shape-command-tests "$@"

# Run the GSettings persistence test with a private bus and temporary settings.
[group("tests")]
run-settingsd-stale-client: _prepare-test
    ./scripts/run-workspace-meson-tests.sh plainroot-settingsd 'GSettings persistence'

# Run the settings preservation and rollback checks with temporary settings.
[group("tests")]
run-settingsd-test-settings: _prepare-test
    ./scripts/run-workspace-meson-tests.sh plainroot-settingsd 'settings preservation and rollback'

[group("tests")]
[positional-arguments]
run-toolkit-shortcut-tests *args: _prepare-test
    ./scripts/run-workspace.sh plainroot-toolkit/plainroot-toolkit-shortcut-tests "$@"

[group("tests")]
[positional-arguments]
run-ui-dropdown-tests *args: _prepare-test
    ./scripts/run-workspace.sh plainroot-ui/plainroot-ui-dropdown-tests "$@"

[group("tests")]
[positional-arguments]
run-ui-input-handling-tests *args: _prepare-test
    ./scripts/run-workspace.sh plainroot-ui/plainroot-ui-input-handling-tests "$@"

[group("tests")]
[positional-arguments]
run-ui-layout-tests *args: _prepare-test
    ./scripts/run-workspace.sh plainroot-ui/plainroot-ui-layout-tests "$@"

[group("tests")]
[positional-arguments]
run-ui-rich-text-rtl-tests *args: _prepare-test
    ./scripts/run-workspace.sh plainroot-ui/plainroot-ui-rich-text-rtl-tests "$@"

[group("tests")]
[positional-arguments]
run-ui-views-tests *args: _prepare-test
    ./scripts/run-workspace.sh plainroot-ui/plainroot-ui-views-tests "$@"

[group("tests")]
[positional-arguments]
run-ui-widgets-tests *args: _prepare-test
    ./scripts/run-workspace.sh plainroot-ui/plainroot-ui-widgets-tests "$@"

[group("tests")]
[positional-arguments]
run-wallpaperd-config-tests *args: _prepare-test
    ./scripts/run-workspace.sh plainroot-wallpaperd/plainroot-wallpaperd-config-tests "$@"

# Run the registered plugin loader cases, or pass a module path for debugging.
[group("tests")]
[positional-arguments]
run-plugins-loader-tests *args: _prepare-test
    if (($#)); then ./scripts/run-workspace.sh plainroot-plugins/plainroot-plugins-plugin-loader-tests "$@"; \
    else ./scripts/run-workspace-meson-tests.sh plainroot-plugins 'plugin loader' 'sound visualizer *'; fi

alias run-wallpaperd-plugin-loader-tests := run-plugins-loader-tests

[group("tests")]
[positional-arguments]
run-wallpaperd-scene-tests *args: _prepare-test
    ./scripts/run-workspace.sh plainroot-wallpaperd/plainroot-wallpaperd-scene-tests "$@"

# Optionally update repositories and build; refresh the stage before running.
[group("staged")]
[positional-arguments]
run-staged *args:
    ./scripts/run-staged.sh "$@"

# Run a staged program with the desktop daemons on a private D-Bus session.
[group("staged")]
[positional-arguments]
run-staged-session *args:
    @./scripts/run-staged-session.sh "$@"

# Open a shell that keeps the private staged session and its daemons alive.
[group("staged")]
[positional-arguments]
staged-session *options:
    @./scripts/run-staged-session.sh "$@" -- bash

# Open a shell or run a command in the active staged session.
[group("staged")]
[positional-arguments]
attach-staged-session *args:
    ./scripts/attach-staged-session.sh "$@"

# Open Firefox with the persistent development profile on the staged session bus.
[group("staged")]
[positional-arguments]
run-staged-firefox *urls:
    ./scripts/run-staged-firefox.sh "$@"

# Open a private staged session with Plainroot selected for FileChooser tests.
[group("staged")]
[positional-arguments]
staged-filechooser-session *options:
    PLAINROOT_STAGED_FILECHOOSER=1 ./scripts/run-staged-session.sh "$@" -- bash

# Launch the staged Editor directly with Plainroot FileChooser routing enabled.
[group("staged")]
[positional-arguments]
staged-filechooser-editor *args:
    PLAINROOT_STAGED_FILECHOOSER=1 ./scripts/run-staged-session.sh plainroot-editor "$@"

# Stop the staged session and its child processes from another terminal.
[group("staged")]
stop-staged-session:
    ./scripts/stop-staged-session.sh

# Update submodules to their configured branches; review and commit the pins.
[group("repos")]
update:
    git submodule update --remote --merge

# Show submodule pins, worktree changes, and configured upstream status.
[group("repos")]
status:
    {{quote(shared_scripts / "bin/workspace-repos")}} . status

# Preflight first-party branches, then push components before publishing pins.
[group("repos")]
push:
    {{quote(shared_scripts / "bin/workspace-repos")}} . push plainroot-scripts
