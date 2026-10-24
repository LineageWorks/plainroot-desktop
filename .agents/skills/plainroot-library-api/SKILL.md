---
name: plainroot-library-api
description: Design, extract, or evolve Plainroot shared-library APIs, ABI boundaries, Meson packaging, and consumer integration.
---

# Plainroot Library API

Use this skill when creating a Plainroot shared library, extracting code from a
consumer, changing an installable public API, or adding another project as a
library consumer.

## Establish the boundary first

- Extract code only when a real consumer or stable shared responsibility
  demonstrates the boundary. Keep application policy and configuration schema
  in their owning application.
- Give each library one focused responsibility and keep dependencies acyclic.
  Keep Wayland, Vulkan, UI, audio capture, or other backend types out of
  platform-neutral APIs unless that library explicitly owns the backend.
- Before designing an API, inspect sibling libraries and third-party APIs for
  an existing implementation or contract that should be reused.

## Public ABI

- Implement complex shared code in C++ behind a versioned C-compatible public
  API. Use opaque handles, explicit creation/destruction, documented ownership,
  borrowed-buffer lifetimes, thread safety, and stable error results.
- Keep public headers under `include/plainroot/...`; keep implementation
  headers private. Export only intended symbols with explicit visibility and a
  versioned symbol map where the project uses one.
- Make structures extensible with the established ABI conventions, such as
  `struct_size` and explicit ABI versions. Add API versions or entry points
  additively; do not silently change the meaning or layout of an existing
  public structure.
- Do not expose C++ standard-library types, exceptions, backend handles, or
  private implementation details across the C ABI. Add thin C++ wrappers only
  when they improve real consumer ergonomics; defer Rust wrappers until the
  underlying contract stabilizes.

## Meson and consumer integration

- Install the shared library, public headers, pkg-config metadata, and required
  runtime assets through Meson. Declare public dependencies accurately and
  keep private implementation dependencies private where Meson permits.
- Verify both workspace uninstalled metadata and the installed/staged consumer
  path. Use `plainroot-workspace-build`; do not use a host-installed copy of a
  Plainroot library to validate a workspace change accidentally.
- Update the consumer build files and docs to use the library's public
  dependency module. Keep example code small and focused on ownership and
  lifetime semantics.
- Update the library's ABI/version metadata when compatibility changes, and
  keep the superproject submodule pointer separate from the library's own
  source commit. Do not push or publish unless requested.

Before committing, inspect the public header diff, exported symbols, Meson
install metadata, and consumer changes. Run the relevant checks required by
the task and repository instructions; avoid unrelated full-workspace cleanup.
