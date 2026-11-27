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
- The debug script selects Settingsd and Wallpaperd by default. Use
  `--daemons`, `--enable-daemon`, and `--disable-daemon` to change startup.
  Do not launch a showcase or another consumer unless the user explicitly
  requests it.
- Keep the session nested and isolated. Do not kill host Hyprland processes or
  change the host compositor configuration to troubleshoot the nested session.
- Stop the foreground debug-session command with Ctrl+C so its cleanup handler
  can stop wallpaperd and save logs.

## Starting and preparing

The script supports monitor count and phone, tablet, or laptop profiles, plus
an orientation override. Keep the requested native width and height intact;
orientation is represented by the nested output transform. Report both native
window dimensions and logical rendered dimensions when they matter.

The `debug-session` Just recipe uses `_prepare-run` and
`workspace.sh build-if-needed`. Set `PLAINROOT_REBUILD=0` to reuse a complete
build tree. An incomplete tree still triggers a build. The debug launcher uses
the configured workspace project library directories.

Wallpaperd reads background settings from the nested session's dedicated
Settingsd. Unassigned outputs start black. Use the current Settingsd values
and the wallpaperd log when diagnosing a background mismatch.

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
