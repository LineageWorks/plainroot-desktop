# lattice-desktop

`lattice-desktop` coordinates the independent LatticeDesktop repositories,
similar to the COSMIC Epoch workspace. Component code remains in its own
repository; this repository pins known-compatible commits as Git submodules
and provides top-level developer tasks with `just`.

## Checkout

```sh
git clone --recurse-submodules git@github.com:PraxionLinux/lattice-desktop.git
cd lattice-desktop
```

The root workspace is a separate Git repository. Each component remains an
independent repository and can also be cloned and developed by itself.

## Tasks

```sh
just              # list available tasks
just build        # configure and build all Meson components
just test         # build, then run each component's Meson tests
just stage        # install to .stage/usr without sudo or system changes
just debug-session # build and start a separate Hyprland session
just run-showcase # build incrementally and run from the build tree
just run-staged PROGRAM [ARGS...] # run with staged runtime paths after `just stage`
just status       # show pinned submodule commits
just update       # update submodules to their configured branches
```

Meson remains the build system for each project. Build directories are kept in
the workspace's `build/` directory. Build-tree pkg-config metadata lets each
consumer use its freshly built dependencies without installing between builds.
The build is deterministic with respect to the submodule pins; it does not
fetch or update dependencies as a side effect.

`just debug-session` builds the workspace and starts Hyprland with
`config/hyprland-debug.lua`, without loading the normal user config. The small
config disables animations, blur, and shadows, starts WezTerm, and launches the
build-tree `lattice-wallpaperd`. `ALT + SUPER + RETURN` opens WezTerm and
`ALT + SUPER + A` opens the build-tree `lattice-appearance`. Reusing either
shortcut focuses its existing window, and rapid repeated launches are ignored
while the first window is starting.
`ALT + SUPER + 1..9` switches workspaces, `ALT + SUPER + LEFT/RIGHT` moves
between adjacent workspaces, and adding `SHIFT` to a number shortcut moves the
focused window to that workspace. `ALT + SUPER + SHIFT + Q` exits the debug
session. The wallpaper daemon is stopped when the debug compositor exits. Run
the recipe from a spare TTY for a separate compositor session. Set
`HYPRLAND_BIN` to select a locally built compositor, for example:

```sh
HYPRLAND_BIN=/mnt/store/myos/Hyprland/auto-build/Hyprland just debug-session
```

The wallpaper config defaults to
`$XDG_CONFIG_HOME/lattice-wallpaperd/01-calm-coast.lua` (or
`~/.config/lattice-wallpaperd/01-calm-coast.lua`); override it with
`LATTICE_WALLPAPERD_CONFIG`. `just run-showcase` can then be run from WezTerm
inside the debug session. It uses the build-tree shared libraries, so no stage
or reinstall is needed while developing. `just stage` remains available for a
later staged-install workflow and writes under `.stage/usr` without replacing
system packages. Run `just run-staged PROGRAM [ARGS...]` to launch staged
programs.

Set `LATTICE_BUILD_ROOT`, `LATTICE_BUILD_TYPE`, `LATTICE_BUILD_JOBS`,
`LATTICE_PREFIX`, or `LATTICE_STAGE_ROOT` to override the corresponding local
defaults. Component updates are explicit: run `just update`, inspect the
resulting submodule changes, then commit the compatible set of pins.

## Components

The submodules include the shared libraries, applications, documentation, and
art assets. `third_party/md4c` pins the upstream Markdown parser required by
`lattice-ui-mdviewer`.
