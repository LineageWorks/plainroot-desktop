---
name: plainroot-audio-visualizer
description: Build or diagnose Plainroot audio visualizations across PipeWire source selection, Cava analysis, normalized visualizer data, Lua views, and rendering.
---

# Plainroot Audio Visualizer

Use this skill when implementing or diagnosing audio capture, spectrum or
waveform data, visualizer bars/views, or the path from audio input to visible
visual output.

## Keep the layers separate

- `plainroot-audio` owns PipeWire capture and Cava spectrum analysis. The
  application owns source discovery and selection.
- `plainroot-audio-visualizer` is a renderer-neutral transform. It consumes a
  caller-owned snapshot and produces normalized bar levels; it owns no audio
  capture, device selection, UI, Wayland, or rendering backend.
- Views such as `bars.lua`, `wave.lua`, `wave_line.lua`, and
  `spectrum_waves.lua` consume host-provided normalized data and theme colors.
  The consumer chooses their layout, draw target, and layer.
- Keep view-specific rendering or configuration out of capture and transform
  libraries. Use the layer that owns the behavior being changed.

## Verify source selection and snapshots

- Determine the configured source kind: default output monitor, named input
  node, or named output-monitor node. Discover current PipeWire nodes and verify
  the exact selected monitor/source; a sink name and its monitor source are not
  interchangeable. Do not hardcode one machine's node name as a project-wide
  default.
- Confirm connection and streaming state, sequence updates, sample rate,
  channel counts, waveform/spectrum lengths, silence, underruns, and finite
  value ranges. Distinguish a connected-but-silent source from a capture or
  analyzer failure.
- Respect caller buffer capacities and the snapshot contract. Spectrum count
  is bins multiplied by channels and is channel-major; pass only valid data for
  the lifetime promised by the API. Reject or diagnose non-finite or
  denormalized values before they reach a view.
- For named output monitoring, verify playback is routed through that output
  while checking capture. A microphone/input node will not visualize system
  playback.

## Verify transformation and drawing

- Configure `bar_count` explicitly when the view supports it. Keep the number
  of output levels, the Lua view's requested count, and emitted draw commands
  consistent with the available logical width.
- Use visualizer options for grouping, exponent, fallback, and v2 attack/release
  smoothing. Calls that process, reset, or reconfigure a stateful v2 handle
  must be serialized; pass meaningful elapsed time and reset history when the
  underlying configuration or source changes.
- Inspect normalized output ranges before the renderer. Then inspect view
  geometry, target, theme color/alpha, surface size, and layer. Generated bars
  or draw commands alone do not prove visible presentation; use
  `plainroot-render-pipeline-debugging` for the downstream frame path.
- Keep coordinate units logical and derive layout from the supplied render
  area so views work across output sizes and transformed displays.

Use `plainroot-audio/README.md`,
`plainroot-audio-visualizer/README.md`, and the wallpaperd plugin ABI for the
current contracts. The `audio-visualizer-test` consumer can isolate capture and
transform behavior when a user asks to run it; do not launch it or another app
automatically. Use `plainroot-workspace-build` for build and staged-runtime
selection.
