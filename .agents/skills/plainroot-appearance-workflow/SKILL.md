---
name: plainroot-appearance-workflow
description: Develop or diagnose PlainrootDE Appearance wallpaper, palette, preview, theme-apply, and settings behavior.
---

# Plainroot Appearance Workflow

Use this skill for changes to `plainroot-appearance`, especially wallpaper
selection, dynamic palettes, theme preview, applying desktop appearance, and
generated theme artifacts.

## Preserve the preview and apply boundary

- Treat selected wallpaper, palette source and strategy, style profile, color
  mode, and monitor target as draft state until the user chooses **Apply to
  desktop**. Preview changes update the Appearance window; they must not change
  wallpaperd, persistent settings, or generated theme files.
- Keep **Apply to desktop** as the visible, final action for applying the
  appearance. Do not remove it, hide it behind a selection change, or make
  ordinary wallpaper/light/dark choices apply immediately.
- Do not add confirmation dialogs for ordinary preview changes or color-mode
  selection. A confirmation needs a separate, concrete destructive action.
- Choosing a monitor for the current preview is distinct from saving it as the
  default output. Preserve the explicit default-output action and its settings
  contract.
- On Apply, use `plainroot-settings-client` for persistent settings and let
  subscribed consumers respond to the settings changes. Do not edit daemon
  storage files or make wallpaperd configuration the source of applied state.

## Generate coherent themes

- Follow Material 3 dynamic-color roles and the existing Appearance pipeline:
  wallpaper sampling provides seed colors, Material Color Utilities generates
  semantic roles, and the selected palette strategy remains part of generated
  theme identity.
- Preserve a real `primary` role and its paired `on_primary` and container
  roles. Do not substitute a legacy accent role or a black fallback for primary.
  Check the whole light and dark schemes, including readable foregrounds and
  contrast, when changing the generator.
- The default output is the strongest wallpaper influence. Keep selection
  identity independent from the selected monitor; do not silently mix other
  outputs into the palette without an explicit product decision.
- Generate the Plainroot theme manifest and exported integration files from
  the same selection snapshot. Report a successful Apply only after required
  writes and settings updates succeed; handle partial failure without leaving
  the UI claiming that unapplied state is active.
- Keep generated-file ownership with Appearance. Treat GTK and terminal
  exports as consumer integrations: do not assume every app honors them or
  edits the host configuration unless the user explicitly requested that.

## UI and workflow

Inspect `plainroot-appearance/README.md` and the current Apply, theme, and
selection code before changing behavior. Apply `material-design-3` for visual
decisions and `plainroot-consumer-localization` for UI strings and RTL.
Preserve clear labels and readable text/background pairings; the Apply button
must remain legible in every generated theme.

Use `plainroot-workspace-build` for build/stage semantics. Use
`plainroot-debug-session` only when runtime inspection is needed, and launch no
extra consumer unless the user asks for it.
