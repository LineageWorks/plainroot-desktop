set shell := ["bash", "-euo", "pipefail", "-c"]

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
    test -f .stage/usr/share/dbus-1/services/org.lattice.Settingsd.service || { echo "Run just stage first." >&2; exit 1; }
    test -f .stage/usr/share/systemd/user/lattice-settingsd.service || { echo "Run just stage first." >&2; exit 1; }
    test -f .stage/usr/share/systemd/user/lattice-wallpaperd.service || { echo "Run just stage first." >&2; exit 1; }
    test -x .stage/usr/bin/lattice-settingsd || { echo "Run just stage first." >&2; exit 1; }
    sudo install -Dm755 .stage/usr/bin/lattice-settingsd /usr/bin/lattice-settingsd
    sudo install -Dm644 .stage/usr/share/dbus-1/services/org.lattice.Settingsd.service /usr/share/dbus-1/services/org.lattice.Settingsd.service
    sudo install -Dm644 .stage/usr/share/systemd/user/lattice-settingsd.service /usr/share/systemd/user/lattice-settingsd.service
    sudo install -Dm644 .stage/usr/share/systemd/user/lattice-wallpaperd.service /usr/share/systemd/user/lattice-wallpaperd.service
    systemctl --user daemon-reload

# Reload the user systemd manager after service files change.
reload-services:
    systemctl --user daemon-reload

# Build locally, then run a separate Hyprland session with the debug Lua config.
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
    mkdir -p "$HOME/lattice-debug-data"
    grim -o "{{monitor}}" "$HOME/lattice-debug-data/screenshot-{{monitor}}-$(date +%Y%m%d-%H%M%S).png"

# Record a monitor in the active debug session; press Ctrl+C to stop.
debug-record monitor:
    mkdir -p "$HOME/lattice-debug-data" && wf-recorder -o "{{monitor}}" -f "$HOME/lattice-debug-data/recording-{{monitor}}-$(date +%Y%m%d-%H%M%S).mp4"

# Build if needed and run the showcase from the build tree.
# Invoke this recipe from WezTerm inside the debug Hyprland session.
run-showcase:
    ./scripts/update-repos-if-requested.sh
    ./scripts/workspace.sh build-if-needed
    ./build/lattice-toolkit/lattice-toolkit-showcase

# Build if needed and run the empty top panel on every connected output.
run-panel:
    ./scripts/update-repos-if-requested.sh
    ./scripts/workspace.sh build-if-needed
    ./build/lattice-panel/lattice-panel

# Build if needed and run the standalone audio visualizer test app with debug logs.
# Invoke this recipe from WezTerm inside the debug Hyprland session.
audio-visualizer-test:
    ./scripts/update-repos-if-requested.sh
    ./scripts/workspace.sh build-if-needed
    ./scripts/workspace.sh build-audio-visualizer-test
    ./build/lattice-audio-visualizer-test/lattice-audio-visualizer-test --debug

# Optionally update repositories and build; refresh the stage before running.
run-staged *args:
    ./scripts/run-staged.sh {{args}}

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
    git submodule foreach --quiet 'case "$displaypath" in lattice-*) if test -n "$(git status --porcelain)"; then echo "Commit or stash changes in $displaypath before pushing." >&2; exit 1; fi; if test -z "$(git branch --show-current)"; then echo "Detached HEAD in $displaypath; switch to a branch before pushing." >&2; exit 1; fi ;; esac'
    git submodule foreach --quiet 'case "$displaypath" in lattice-*) echo "==> Pushing $displaypath"; git -c "url.https://github.com/.insteadOf=git@github.com:" push --set-upstream origin HEAD ;; esac'
    echo "==> Pushing lattice-desktop"
    git -c "url.https://github.com/.insteadOf=git@github.com:" push --set-upstream origin HEAD
