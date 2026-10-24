set shell := ["bash", "-euo", "pipefail", "-c"]

# Locale selector for localized consumer apps. Defaults to English; use
# `just --set locale system run-showcase` to follow the session locale.
locale := "en"

default:
    @just --list

# Build all pinned Meson projects against each other's uninstalled packages.
build:
    ./scripts/workspace.sh build

# Build, then run each project's Meson test suite.
test:
    ./scripts/workspace.sh test

# Install the built projects into .stage/usr without touching the system.
stage:
    ./scripts/workspace.sh stage

# Install settingsd with its D-Bus activation file and both systemd user units.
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
reload-services:
    systemctl --user daemon-reload

# Build locally, then run a separate Hyprland session with the debug Lua config.
# Use a profile and orientation to open a sized nested display. Pass `-- APP`
# to start a consumer automatically in that session.
debug-session *args: build
    ./scripts/debug-session.sh {{args}}

# Capture a still image from a monitor in the active debug session.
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
debug-record monitor:
    mkdir -p "$HOME/plainroot-debug-data" && wf-recorder -o "{{monitor}}" -f "$HOME/plainroot-debug-data/recording-{{monitor}}-$(date +%Y%m%d-%H%M%S).mp4"

# Prepare the uninstalled workspace dependencies before launching a build-tree
# executable. Set PLAINROOT_REBUILD=0 to reuse the current build.
_prepare-run:
    ./scripts/update-repos-if-requested.sh
    ./scripts/workspace.sh build-if-needed

# Run an application executable from the workspace build tree.
run-about *args: _prepare-run
    ./scripts/run-localized.sh {{quote(locale)}} "$PWD/build/plainroot-about/po" ./build/plainroot-about/plainroot-about {{args}}

# Build the primary large-scale Lua UI consumer against workspace libraries.
build-billiards:
    ./scripts/workspace.sh build-if-needed

# Run the billiards consumer with the shared locale selector.
run-billiards *args: build-billiards
    ./scripts/run-localized.sh {{quote(locale)}} "$PWD/build/plainroot-billiards/po" ./build/plainroot-billiards/plainroot-billiards {{args}}

# Build the calculator as part of the desktop workspace.
build-calculator:
    ./scripts/update-repos-if-requested.sh
    ./scripts/workspace.sh build-if-needed

# Run the calculator with the shared locale selector.
run-calculator *args: build-calculator
    ./scripts/run-localized.sh {{quote(locale)}} "$PWD/build/plainroot-calculator/po" ./build/plainroot-calculator/plainroot-calculator {{args}}

# Build the separate C++ text-editor consumer against workspace libraries.
build-editor:
    ../plainroot-editor/scripts/build.sh

# Run Plainroot Editor with current workspace libraries and selected locale.
run-editor *args:
    PLAINROOT_LOCALE={{quote(locale)}} ../plainroot-editor/scripts/run.sh {{args}}

run-appearance *args: _prepare-run
    ./scripts/run-localized.sh {{quote(locale)}} "$PWD/build/plainroot-appearance/po" ./build/plainroot-appearance/plainroot-appearance {{args}}

run-settingsd *args: _prepare-run
    ./build/plainroot-settingsd/plainroot-settingsd {{args}}

run-wallpaperd *args: _prepare-run
    ./build/plainroot-wallpaperd/plainroot-wallpaperd {{args}}

# Invoke the showcase from a terminal inside the debug Hyprland session.
run-showcase *args: _prepare-run
    ./scripts/run-localized.sh {{quote(locale)}} "$PWD/build/plainroot-toolkit/po" ./build/plainroot-toolkit/plainroot-toolkit-showcase {{args}}

# Run the standalone toolkit todo-list example.
run-todos *args: _prepare-run
    ./scripts/run-localized.sh {{quote(locale)}} "$PWD/build/plainroot-toolkit/examples/todos/po" ./build/plainroot-toolkit/examples/todos/plainroot-toolkit-todos {{args}}

# Run the standalone Lua-authored todo example with native host-owned state.
run-lua-todos *args: _prepare-run
    ./scripts/run-localized.sh {{quote(locale)}} "$PWD/build/plainroot-toolkit/examples/lua_todos/po" ./build/plainroot-toolkit/examples/lua_todos/plainroot-toolkit-lua-todos {{args}}

# Build if needed and run panels from the panel's optional configuration.
run-panel *args: _prepare-run
    ./build/plainroot-panel/plainroot-panel {{args}}

# Build and run the standalone audio visualizer test app with debug logs.
run-audio-visualizer-test *args: _prepare-run
    ./scripts/workspace.sh build-audio-visualizer-test
    ./build/plainroot-audio-visualizer-test/plainroot-audio-visualizer-test --debug {{args}}

# Keep the previous command name available.
alias audio-visualizer-test := run-audio-visualizer-test

# Run an individual existing test executable for focused debugging.
run-core-log-api-test *args: _prepare-run
    ./build/plainroot-core/plainroot-core-log-api-test {{args}}

run-core-log-concurrency-test *args: _prepare-run
    ./build/plainroot-core/plainroot-core-log-concurrency-test {{args}}

run-gfx-vulkan-polygon-mesh-tests *args: _prepare-run
    ./build/plainroot-gfx-vulkan/plainroot-gfx-vulkan-polygon-mesh-tests {{args}}

run-gfx-vulkan-shape-frame-tests *args: _prepare-run
    ./build/plainroot-gfx-vulkan/plainroot-gfx-vulkan-shape-frame-tests {{args}}

run-gfx-vulkan-shape-render-tests *args: _prepare-run
    ./build/plainroot-gfx-vulkan/plainroot-gfx-vulkan-shape-render-tests {{args}}

run-gfx-vulkan-solid-shape-tests *args: _prepare-run
    ./build/plainroot-gfx-vulkan/plainroot-gfx-vulkan-solid-shape-tests {{args}}

run-gfx-vulkan-text-tests *args: _prepare-run
    ./build/plainroot-gfx-vulkan/plainroot-gfx-vulkan-text-tests {{args}}

run-render-shape-command-tests *args: _prepare-run
    ./build/plainroot-render/plainroot-render-shape-command-tests {{args}}

run-settingsd-stale-client *args: _prepare-run
    ./build/plainroot-settingsd/stale-settings-client {{args}}

run-settingsd-test-settings *args: _prepare-run
    ./build/plainroot-settingsd/test-settings {{args}}

run-toolkit-shortcut-tests *args: _prepare-run
    ./build/plainroot-toolkit/plainroot-toolkit-shortcut-tests {{args}}

run-ui-dropdown-tests *args: _prepare-run
    ./build/plainroot-ui/plainroot-ui-dropdown-tests {{args}}

run-ui-input-handling-tests *args: _prepare-run
    ./build/plainroot-ui/plainroot-ui-input-handling-tests {{args}}

run-ui-layout-tests *args: _prepare-run
    ./build/plainroot-ui/plainroot-ui-layout-tests {{args}}

run-ui-rich-text-rtl-tests *args: _prepare-run
    ./build/plainroot-ui/plainroot-ui-rich-text-rtl-tests {{args}}

run-ui-views-tests *args: _prepare-run
    ./build/plainroot-ui/plainroot-ui-views-tests {{args}}

run-ui-widgets-tests *args: _prepare-run
    ./build/plainroot-ui/plainroot-ui-widgets-tests {{args}}

run-wallpaperd-config-tests *args: _prepare-run
    ./build/plainroot-wallpaperd/plainroot-wallpaperd-config-tests {{args}}

run-wallpaperd-layout-tests *args: _prepare-run
    ./build/plainroot-wallpaperd/plainroot-wallpaperd-layout-tests {{args}}

run-wallpaperd-plugin-loader-tests *args: _prepare-run
    ./build/plainroot-wallpaperd/plainroot-wallpaperd-plugin-loader-tests {{args}}

run-wallpaperd-scene-tests *args: _prepare-run
    ./build/plainroot-wallpaperd/plainroot-wallpaperd-scene-tests {{args}}

run-wallpaperd-ui-scene-tests *args: _prepare-run
    ./build/plainroot-wallpaperd/plainroot-wallpaperd-ui-scene-tests {{args}}

# Optionally update repositories and build; refresh the stage before running.
run-staged *args:
    ./scripts/run-staged.sh {{args}}

# Run a staged program with a private D-Bus session and staged settingsd.
run-staged-session *args:
    ./scripts/run-staged-session.sh {{args}}

# Open a shell that keeps the staged D-Bus/settingsd session alive.
staged-session:
    ./scripts/run-staged-session.sh bash

# Stop the staged session and its child processes from another terminal.
stop-staged-session:
    ./scripts/stop-staged-session.sh

# Update submodules to their configured branches; review and commit the pins.
update:
    git submodule update --remote --merge

# Show the pinned commits for every component and external source dependency.
status:
    git submodule status

# Push clean first-party project branches over HTTPS before publishing pins.
# Vendored third-party sources such as md4c are excluded from the push loop.
push:
    test -z "$(git status --porcelain)" || { echo "Commit or stash workspace changes before pushing." >&2; exit 1; }
    git submodule foreach --quiet 'case "$displaypath" in plainroot-*) if test -n "$(git status --porcelain)"; then echo "Commit or stash changes in $displaypath before pushing." >&2; exit 1; fi; if test -z "$(git branch --show-current)"; then echo "Detached HEAD in $displaypath; switch to a branch before pushing." >&2; exit 1; fi ;; esac'
    git submodule foreach --quiet 'case "$displaypath" in plainroot-*) echo "==> Pushing $displaypath"; git -c "url.https://github.com/.insteadOf=git@github.com:" push --set-upstream origin HEAD ;; esac'
    echo "==> Pushing plainroot-desktop"
    git -c "url.https://github.com/.insteadOf=git@github.com:" push --set-upstream origin HEAD
