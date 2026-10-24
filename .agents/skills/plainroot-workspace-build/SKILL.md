---
name: plainroot-workspace-build
description: Build, test, stage, and run PlainrootDE workspace projects while keeping build-tree and staged dependencies clear.
---

# Plainroot Workspace Build

Use this skill for development builds, project tests, staged installs, and
running workspace consumers against the intended PlainrootDE libraries.

## Check before acting

- Work from `plainroot-desktop`. Inspect `git status --short --branch` and
  submodule status first; preserve unrelated edits and pointer changes.
- Read the relevant `Justfile` recipe and `scripts/workspace.sh` or
  `scripts/run-staged.sh` path before assuming a flag applies to it.
- Do not update submodules, install into `/usr`, or change host services unless
  requested. `PLAINROOT_UPDATE_REPOS=1` is an explicit request to update
  repositories; it defaults to off.
- Use the exact variable spelling `PLAINROOT_REBUILD` and `PLAINROOT_STAGE`.

## Build and test semantics

- `just build` invokes the unconditional workspace build. It configures and
  builds all projects even when `PLAINROOT_REBUILD=0` is set.
- `PLAINROOT_REBUILD=0` affects `workspace.sh build-if-needed` and the build
  portion of `stage`. It reuses a complete Meson build tree; if any project
  tree is missing setup files, the workspace is incomplete and must be set up
  and built.
- `just test` builds the workspace and then runs its project test suites. Do
  not run tests unless asked or required by the task instructions.
- The current `debug-session` Just recipe depends on unconditional `build`.
  Check that dependency before telling the user the rebuild flag will be
  honored. If reusing artifacts, either fix the recipe when requested or
  clearly explain the current behavior.

## Build tree and staged prefix

- Workspace builds use each project's Meson uninstalled metadata through the
  workspace `PKG_CONFIG_PATH`; inspect Meson output when verifying which local
  Plainroot libraries a project resolved.
- `just stage` installs built outputs under `.stage/usr` and stages the
  wallpaperd config. It does not install into the host system.
- `just run-staged ...` first runs `build-if-needed`. `PLAINROOT_STAGE=1`
  refreshes the staged prefix; `PLAINROOT_STAGE=0` reuses it and can therefore
  run stale staged binaries or resources after source changes.
- `run-staged.sh` puts staged executables and libraries first in `PATH` and
  `LD_LIBRARY_PATH`, and configures staged XDG data and shader paths. Distinguish
  a build-tree executable from the libraries and resources loaded from `.stage`.
- `just run-staged-session ...` uses the staged runtime environment with a
  private D-Bus session and staged settings daemon. It is separate from the
  nested Hyprland debug session.
- A staged prefix intentionally contains project outputs, not every external
  system dependency. Verify Plainroot project libraries resolve from the build
  tree or stage; do not claim the entire process is independent of system
  libraries.

When reporting a run, state whether it used the build tree or `.stage`, whether
build and stage were refreshed or reused, and any unresolved dependency source.
