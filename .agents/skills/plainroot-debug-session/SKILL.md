---
name: plainroot-debug-session
description: Start and diagnose isolated PlainrootDE nested Hyprland sessions, including display profiles, wallpaperd behavior, logs, screenshots, and recordings.
---

# Plainroot Debug Session

Use this skill when a task involves running or diagnosing the nested Hyprland
debug session, testing phone/tablet/laptop display profiles, or collecting
wallpaperd and compositor evidence.

## Session boundaries

- Work from the `plainroot-desktop` repository and inspect its current
  `Justfile` and `scripts/debug-session.sh` before relying on command behavior.
- Preserve existing Git and submodule changes. Do not update repositories,
  rebuild, stage, install, or alter host services unless the user asked for that
  operation.
- The debug script starts wallpaperd automatically. Do not launch a showcase or
  another consumer unless the user explicitly requests it.
- Keep the session nested and isolated. Do not kill host Hyprland processes or
  change the host compositor configuration to troubleshoot the nested session.
- Stop the foreground debug-session command with Ctrl+C so its cleanup handler
  can stop wallpaperd and save logs.

## Starting and preparing

The script supports monitor count and phone, tablet, or laptop profiles, plus
an orientation override. Keep the requested native width and height intact;
orientation is represented by the nested output transform. Report both native
window dimensions and logical rendered dimensions when they matter.

Before starting a session, check how the current `debug-session` Just recipe
prepares its build. In this checkout it depends on the unconditional `build`
recipe, so `PLAINROOT_REBUILD=0 just debug-session ...` still builds. The
`PLAINROOT_REBUILD=0` setting is honored by `workspace.sh build-if-needed` when
the build tree is complete. Do not claim a Just command will reuse artifacts
without checking its dependency chain; if reuse is required, explain the
current recipe behavior and use the already-built session script only after
confirming its required binaries exist.

`PLAINROOT_WALLPAPERD_CONFIG` selects wallpaperd's config for the session.
Inspect the config path and plugin/view settings when a visualizer or wallpaper
does not match expectations. Keep config selection distinct from build and
staging decisions.

## Evidence and diagnosis

- Read the session's own logs before changing code. By default, debug-session
  saves them under
  `~/.local/state/plainroot/desktop/debug-session/` (`session.log`,
  `hyprland.log`, and `wallpaperd.log`).
- Capture a monitor with `just debug-screenshot MONITOR [DELAY_SECONDS]`; record
  it with `just debug-record MONITOR`. These commands save under
  `~/plainroot-debug-data/`. Check the current `Justfile` for exact arguments.
- Correlate screenshots with the matching session logs, profile, orientation,
  selected config, and build state. Separate plugin data generation from
  command submission and visible output when diagnosing rendering.
- Prefer one evidence-backed cause and a focused change. Do not infer GPU or
  driver failure solely from a missing visual element when logs can establish
  whether wallpaperd generated and submitted its render commands.
- Do not run unrelated applications or tests as a diagnostic shortcut. Ask
  before introducing a consumer into the session if the request did not name
  one.
