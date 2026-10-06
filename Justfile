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
debug-session: build
    ./scripts/debug-session.sh

# Build the workspace incrementally and run the showcase from the build tree.
# Invoke this recipe from WezTerm inside the debug Hyprland session.
run-showcase:
    ./scripts/update-repos-if-requested.sh
    ./scripts/workspace.sh build
    ./build/lattice-toolkit/lattice-toolkit-showcase

# Optionally update repositories, rebuild, refresh the stage, and run with staged libraries.
run-staged *args:
    ./scripts/run-staged.sh {{args}}

# Update submodules to their configured branches; review and commit the pins.
update:
    git submodule update --remote --merge

# Show the pinned commits for every component and external source dependency.
status:
    git submodule status
