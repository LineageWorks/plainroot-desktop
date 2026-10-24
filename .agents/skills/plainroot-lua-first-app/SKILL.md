---
name: plainroot-lua-first-app
description: Plan or implement PlainrootDE applications where Lua owns application behavior; distinguish that future runtime from the current declarative Lua UI and canvas APIs.
---

# Plainroot Lua-First Application

Use this skill when the user wants application logic and behavior to live
primarily in Lua, or asks to design or implement that capability in
`plainroot-toolkit`.

## Current readiness

Lua-first application support is **not ready in the current toolkit**.
`plainroot-toolkit-lua` currently loads validated, data-only UI documents and
routes named actions to a C++ host; it does not execute Lua application
callbacks. `plainroot-canvas-lua` runs constrained drawing callbacks but does
not provide application, window, or widget lifecycle. Verify current headers
and examples because these boundaries may change.

When asked to build a Lua-first consumer before the runtime exists, explain
which requested behavior is unsupported and offer two concrete paths: implement
the missing runtime capability as part of the task, or use the existing hybrid
pattern with a C++ behavior host and Lua-described views. Do not silently
convert the app to C++ while claiming it is Lua-first, and do not invent APIs
or put executable functions into `.ui.lua` documents.

## Runtime design and implementation

Treat Lua-first support as an explicit toolkit/runtime project. First define
the smallest capability set the target application needs, then inspect the
current toolkit Lua adapter and use a focused, versioned public contract.
Consider these boundaries before implementing the application:

- Who owns process startup, toolkit application/window lifecycle, Lua state,
  module loading, and orderly shutdown.
- How Lua handlers receive input and emit typed commands or state changes, and
  how callbacks are scheduled on the UI thread.
- How asynchronous work returns results without blocking rendering or touching
  UI objects from worker threads.
- Which host services scripts can access, through explicit typed capabilities
  rather than unrestricted operating-system APIs.
- How app-owned state, persistence, configuration, localization, diagnostics,
  and errors cross the Lua/native boundary.
- Script trust policy, resource limits, cancellation, reload semantics, and
  behavior when a script raises an error or exceeds a limit.
- How executable app modules remain distinct from data-only `.ui.lua`
  documents and renderer-oriented `plainroot-canvas-lua` scripts.

Do not implement every possible scripting feature by default. Keep the first
runtime contract narrow enough for a real consumer, version the public API,
and keep Vulkan and Wayland backend types out of script-facing platform-neutral
contracts. Make unsupported capabilities explicit and fail clearly rather than
silently dropping actions.

For a consumer implementation, apply `plainroot-consumer-localization` and
`material-design-3`. Use `plainroot-workspace-build` for build and staging, and
the hybrid UI skill only for the declarative view portion of an app whose
behavior is still owned by C++.
