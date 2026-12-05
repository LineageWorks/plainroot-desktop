---
name: plainroot-docs-maintenance
description: Keep PlainrootDE project-family and project-local documentation accurate when code, APIs, configuration, dependencies, or workflows change.
---

# Plainroot Documentation Maintenance

Use this skill when an implementation change may affect documented behavior,
public contracts, setup, or project direction. Review both the project-local
documentation and the project-family documentation, then update the scopes the
change actually affects.

## Find the owning documentation

- Read applicable `AGENTS.md` instructions from the workspace and the affected
  project before editing documentation.
- The workspace entry point and development workflows are documented in
  `plainroot-desktop/README.md` and its `Justfile`-related skills.
- Project-family architecture, shared ownership, findings, and roadmaps live in
  the optional private `plainroot-docs/` checkout. When available, read its
  `README.md`, `AGENTS.md`, and the relevant roadmap before making cross-project
  claims. For a standalone checkout, use the owning project's documentation.
- Implementation instructions belong with their owning project: inspect its
  `README.md`, `docs/`, public API comments, examples, and project-specific
  `AGENTS.md` as relevant. Do not move implementation detail into family
  roadmaps when a project document is the right owner.
- Search existing docs for affected terms and claims before creating a new
  document. Add a new page only when it has a distinct audience or lifecycle.

## Decide what needs updating

- Review documentation after changes to user-visible behavior, public APIs or
  ABI, configuration keys and defaults, build/test/install/run workflows,
  dependencies, runtime requirements, security boundaries, or project
  ownership.
- Update project-local documentation for implementation behavior, usage,
  configuration, API contracts, build steps, and debugging instructions.
- Update project-family documentation when the change affects shared
  architecture, ownership boundaries, project order, cross-project contracts,
  or a roadmap milestone. Update `plainroot-docs/README.md` when its index
  changes.
- Update the workspace `README.md` for workspace-level commands, setup,
  submodule policy, or integration behavior.
- A local implementation fix may need only local documentation. Record why a
  family-level doc does not apply; do not add unrelated edits merely to touch
  both scopes.

## Keep documentation factual and maintainable

- Derive descriptions from the implemented code, configuration, and verified
  workflow. Separate current behavior from proposals and future work.
- Preserve established names, paths, defaults, and ownership. Check examples
  against current command syntax and public contracts.
- Prefer editing the existing owner document over copying the same explanation
  into several pages. Link between family and project docs when each needs a
  different level of detail.
- Exclude generated build output, caches, and vendored third-party
  documentation from project documentation edits.
- Preserve unrelated user edits. In a workspace with independent project
  repositories, commit changes in each owning repository and update the
  superproject gitlink only when its pinned commit changes. Do not push unless
  requested.

After the change, report which documentation scopes were reviewed, which files
changed, and why any relevant scope did not need an edit.
