---
name: plainroot-render-pipeline-debugging
description: Diagnose Plainroot rendering problems across scene data, render commands, Vulkan frame submission, Wayland surfaces, transforms, and presentation.
---

# Plainroot Render Pipeline Debugging

Use this skill when an image, widget, plugin, or frame is missing, misplaced,
stale, clipped, or different across outputs in a Plainroot consumer.

## Trace the frame through its owners

Follow the affected content from the consumer toward presentation and identify
the first incorrect or missing stage:

1. Confirm the consumer produced the expected scene, widget state, or visual
   data.
2. Inspect the renderer-neutral `plainroot-render` command list, including
   command count, target identity, geometry, color, and resource references.
3. Confirm `plainroot-gfx-vulkan` accepts and records the commands, binds
   expected resources, submits the intended target frame, and handles
   synchronization and presentation results.
4. Confirm `plainroot-wayland` surface dimensions, output assignment, layer,
   transform, scale, and visibility in the compositor stack.
5. Compare the resulting screenshot or recording with the matching runtime
   logs and exact build/stage state.

Commands generated are not proof that a frame was submitted or became visible.
Keep those observations separate in reports and fixes.

## Coordinate, target, and resource invariants

- Keep authored logical coordinates, surface-local coordinates, output logical
  dimensions, native mode dimensions, and physical pixels distinct. Apply
  output transform and scale exactly once at the documented boundary.
- Verify width and height after 90/270 degree transforms and flipped
  transforms. For debug device profiles, report native host-window dimensions
  separately from the logical rendered area; do not swap requested native
  dimensions to simulate orientation.
- Trace each frame to its intended render target. Do not reuse another output's
  dimensions, frame resources, or damage history. Damage history belongs to the
  target image/swapchain lifecycle and must be invalidated on resource or
  geometry changes.
- Check clipping and layer order before changing geometry. Wallpaperd's
  background and plugin surfaces may occupy different layer-shell levels.
- Verify image orientation, row stride, format, upload lifetime, and sync when
  image content is wrong. Do not change unrelated image loading or transforms
  without evidence.

## Diagnose with evidence

- Read the relevant `plainroot-render`, `plainroot-gfx-vulkan`, Wayland, or
  consumer documentation and source before changing code. Prefer existing
  structured logs and screenshots over adding broad frame-by-frame logs.
- If a command exists but is not visible, check target, geometry, layer, clip,
  blend/alpha, synchronization, and present result in that order before
  attributing the issue to a GPU driver.
- Do not recommend a driver or Mesa change without evidence that isolates a
  backend/device issue. A configured Vulkan GPU or active process alone does
  not prove correct command submission or visible pixels.
- Use `plainroot-debug-session` only when nested Wayland inspection is needed.
  Launch no showcase or consumer unless the user requests it. Use
  `plainroot-workspace-build` to establish which workspace or staged libraries
  are in use.
