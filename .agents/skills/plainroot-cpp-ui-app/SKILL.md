---
name: plainroot-cpp-ui-app
description: Build PlainrootDE consumer applications whose UI composition and application behavior are implemented in C++ with plainroot-toolkit and plainroot-ui.
---

# Plainroot C++ UI Application

Use this skill when an application is implemented in C++ and builds its widget
tree through the native Plainroot UI APIs. Do not use it for applications whose
view tree is described in Lua; use `plainroot-hybrid-ui-app` for those.

## Application structure

- Use `plainroot-toolkit` for application, window, event-loop, and rendering
  lifecycle. Use `plainroot-ui` for the UI context, layout, widgets, themes,
  focus, and input behavior.
- The public interfaces are versioned C APIs. C++ applications may consume
  them directly; do not assume an idiomatic C++ wrapper exists unless the
  repository provides one.
- Keep domain state and service integration in application-owned C++ types.
  Keep UI construction and event handlers organized by feature as the app
  grows; expose reusable higher-level components through supported UI
  composition or extension contracts.
- Follow the ownership and teardown order shown by nearby toolkit consumers.
  Keep callback data alive until its callbacks are detached and associated
  views, windows, and application objects are destroyed.
- UI callbacks run on the application/UI thread. Move blocking work off that
  thread, then post results back through the toolkit application task queue
  before changing widgets or UI-owned state.

## Interaction and presentation

- Treat keyboard focus and navigation as primary. Add pointer and touchpad
  interaction as complementary ways to use the same controls. Preserve clear
  focus indication, logical tab order, and useful accessible names.
- Use parent constraints and window content bounds for layout. Respect
  configured minimum and maximum window sizes; do not solve overflow by
  hardcoding one display profile's dimensions.
- Apply the existing `material-design-3` skill for visual and interaction
  decisions. Apply `plainroot-consumer-localization` for user-facing strings,
  catalog setup, and RTL coverage instead of duplicating those rules here.
- Use toolkit theme roles and settings notifications rather than hardcoding
  colors or reading settings files directly. Persistent desktop settings
  belong to `plainroot-settingsd` through its typed client.

## Project workflow

Inspect nearby C++ consumers, public headers, and Meson targets before choosing
an API. `plainroot-toolkit/examples/todos/` is a native UI example; the
showcase is useful for component patterns. Use `plainroot-workspace-build` for
build and staged-runtime decisions, and `plainroot-debug-session` only when a
nested compositor session is actually needed. Do not launch extra consumers or
the showcase as an automatic step.
