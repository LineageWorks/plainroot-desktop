---
name: plainroot-ui-component-authoring
description: Design, implement, and review reusable Plainroot UI widgets and higher-level components through supported public APIs.
---

# Plainroot UI Component Authoring

Use this skill when adding or changing reusable widgets, UI behavior, or
higher-level components built on `plainroot-ui` and `plainroot-toolkit`.

## Establish the public contract

- Inspect the installed-facing headers under
  `plainroot-ui/include/plainroot/ui/`, the toolkit composition APIs, nearby
  examples, and the exported symbols before choosing an extension approach.
- Prefer composing existing public widgets for app-level components. Do not
  assume consumers can subclass internal C++ widget classes. If a new low-level
  widget behavior is needed and no public extension contract supports it, add
  a deliberate versioned public API rather than depending on private headers or
  implementation symbols.
- Define ownership, callback lifetime, result/error behavior, and thread
  expectations at the same time as the public API. Keep Vulkan, Wayland, and
  renderer-specific types out of `plainroot-ui` contracts.
- Keep reusable component policy separate from app-specific domain logic.
  Applications own their models and commands; a widget exposes user intent and
  presents state through a documented contract.

## Implement complete interaction behavior

- Treat measurement, layout constraints, rendering, focus, keyboard input,
  pointer input, and accessibility as one component contract. Keyboard
  navigation is primary; pointer and compositor gestures supplement it.
- Respect the parent's content bounds and available width. Define useful
  minimum/maximum sizes, wrapping or ellipsis behavior, and scrolling for
  overflow rather than using fixed display dimensions.
- Use semantic theme roles and the existing style system. Do not hardcode
  palette values into a reusable widget. Apply `material-design-3` for
  component roles, states, density, and interaction feedback.
- Support disabled, focused, hovered, pressed, and invalid states where the
  component needs them. Preserve visible focus and accessible names or
  descriptions; check RTL direction and text shaping where text is involved.
- Keep animation consistent with reduced-motion preferences and existing
  toolkit motion contracts.

## Keep the implementation maintainable

Separate distinct responsibilities into focused source and header files when
that makes the implementation easier to change. Use the
`source-file-organization` skill when a change exposes a crowded source file.
Update the public docs and a nearby example when they clarify the supported
composition pattern. Use `plainroot-cpp-ui-app` for native consumer integration,
`plainroot-hybrid-ui-app` for declarative Lua views, and
`plainroot-consumer-localization` for consumer catalogs.
