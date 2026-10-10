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

# Build locally, then run a separate Hyprland session with the debug Lua config.
debug-session *args: build
    ./scripts/debug-session.sh {{args}}

# Capture a still image from a monitor in the active debug session.
debug-screenshot monitor delay_ms="0":
    #!/usr/bin/env bash
    set -euo pipefail
    delay_ms="{{delay_ms}}"
    if [[ ! "$delay_ms" =~ ^[0-9]{1,9}$ ]]; then
        echo "delay must be an integer from 0 to 999999999 milliseconds" >&2
        exit 2
    fi
    delay_ms=$((10#$delay_ms))
    if ((delay_ms > 0)); then
        sleep "$(printf '%d.%03d' "$((delay_ms / 1000))" "$((delay_ms % 1000))")"
    fi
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
