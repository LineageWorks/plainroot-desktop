---
name: plainroot-hybrid-ui-app
description: Build PlainrootDE applications with a C++ host and declarative Lua UI documents using plainroot-toolkit-lua.
---

# Plainroot Hybrid C++ and Lua UI Application

Use this skill when C++ owns an application's lifecycle and behavior while
`.ui.lua` documents describe its toolkit views.

## Keep the boundary clear

- C++ owns application startup and shutdown, domain models, persistence,
  service access, validation that protects application data, and command
  handling.
- Lua UI documents are declarative data. They describe supported widgets,
  layout, localized message descriptors, bindings, reusable components, and
  named actions. Do not put Lua functions, application logic, filesystem
  access, or arbitrary commands in a view document; the current adapter does
  not execute them.
- Treat the view's action IDs as a protocol. Register allowed actions and
  typed argument schemas in the host, validate arguments, and dispatch domain
  changes from C++. Never let a UI document select an arbitrary host operation.
- Keep form drafts local to the view, validate them before committing, and
  repeat relevant validation in the host. Use `state_key` only for values that
  intentionally belong to shared application state; keep state-store ownership
  in the host.

## Bindings, updates, and reloads

- Use local `binding` values to connect controls within a document. Define and
  update typed application state through the host's state store when the value
  must survive across views or reloads.
- Update model collections and widgets from the UI thread. Queue worker results
  through the toolkit application task queue; do not mutate a view from a
  background thread.
- Respect object lifetimes: keep the application, state store, UI context, and
  Lua view alive for as long as their dependent views or callbacks use them.
  Destroy Lua views before clearing their context.
- For development reloads, validate and replace views on the UI thread after
  the active callback returns. A rejected replacement should leave the last
  working view active; refresh cached widget pointers after a successful
  replacement.
- Keep document message descriptors and gettext catalogs aligned. Apply
  `plainroot-consumer-localization` for complete locale coverage and
  `material-design-3` for the UI's visual and interaction decisions.

## Existing patterns

Read `plainroot-toolkit/examples/lua_ui/README.md` for the declarative view
contract and `plainroot-toolkit/examples/lua_todos/` for a C++ host that owns
models and actions while Lua owns the list and form composition. Inspect the
current public `plainroot/toolkit_lua/toolkit_lua.h` API before relying on a
feature. Use `plainroot-workspace-build` for build and staged-runtime details.

Do not treat this pattern as a full Lua application runtime. For requests where
Lua must own application behavior, use `plainroot-lua-first-app` and account
for the runtime capability gap explicitly.
