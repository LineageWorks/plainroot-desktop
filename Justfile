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

# Run the Vulkan toolkit showcase with staged libraries and data paths.
# Invoke this recipe from a terminal inside the debug Hyprland session.
run-showcase:
    ./scripts/run-staged.sh build/lattice-toolkit/lattice-toolkit-showcase

# Update submodules to their configured branches; review and commit the pins.
update:
    git submodule update --remote --merge

# Show the pinned commits for every component and external source dependency.
status:
    git submodule status
