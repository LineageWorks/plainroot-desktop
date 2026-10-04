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

`just run-showcase` builds incrementally and runs the showcase directly from
the build tree; Meson embeds paths to its build-tree shared libraries, so no
stage or reinstall is needed while developing. Run it from a terminal inside
the dedicated debug Hyprland session. `just stage` uses `/usr` as the
configured prefix and stages the package tree under `.stage/`; use
`just run-staged PROGRAM [ARGS...]` to exercise that staged install without
replacing system packages.

Set `LATTICE_BUILD_ROOT`, `LATTICE_BUILD_TYPE`, `LATTICE_BUILD_JOBS`,
`LATTICE_PREFIX`, or `LATTICE_STAGE_ROOT` to override the corresponding local
defaults. Component updates are explicit: run `just update`, inspect the
resulting submodule changes, then commit the compatible set of pins.

## Components

The submodules include the shared libraries, applications, documentation, and
art assets. `third_party/md4c` pins the upstream Markdown parser required by
`lattice-ui-mdviewer`.
