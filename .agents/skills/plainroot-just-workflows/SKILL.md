---
name: plainroot-just-workflows
description: Add, edit, and compose PlainrootDE Just recipes and scripts while preserving argument, environment, build, and side-effect semantics.
---

# Plainroot Just Workflows

Use this skill when changing the desktop `Justfile`, adding a development
command, composing existing commands into a workflow, or deciding whether
orchestration belongs in Just or a script.

## Inspect the command graph first

- Read the target recipe, every prerequisite it invokes, and any scripts those
  recipes call. Check accepted arguments, environment variables, and side
  effects before changing the workflow.
- A recipe dependency is executable workflow, not documentation. Follow the
  full dependency chain and confirm it matches the intended behavior; do not
  attach an unconditional build or stage recipe when the caller expects reuse.
- Keep Just recipes as named user entry points and composition. Put substantial
  branching, validation, traps, cleanup, or state management in a focused
  script, then call that script from Just.
- Prefer one shared preparation recipe only when every caller genuinely needs
  the same preparation. Keep unrelated consumers and runtime sessions out of a
  generic build prerequisite.

## Preserve build and stage controls

- `just build` is an unconditional workspace build. `PLAINROOT_REBUILD=0` is
  honored only by paths that call `workspace.sh build-if-needed` or the
  corresponding conditional build portion of staging; an incomplete build
  tree still needs setup.
- `run-staged.sh` independently controls stage refresh with `PLAINROOT_STAGE`:
  `1` refreshes `.stage`, while `0` reuses it. Do not confuse build reuse with
  stage reuse.
- `PLAINROOT_UPDATE_REPOS=1` opts into submodule updates. Do not make repository
  updates an implicit side effect of ordinary build or run commands.
- Session recipes need the same build-tree executables as local app recipes.
  Route them through the reuse-aware preparation path and inspect the live
  dependency chain before promising reuse. Confirm required executables still
  exist when the user explicitly requests artifact reuse.
- Use `plainroot-workspace-build` for the details of workspace and staged
  library resolution.

## Keep commands predictable

- Give commands names that reveal their action and scope. Keep `just --list`
  useful with concise comments for non-obvious targets; private preparation
  recipes should remain internal.
- Put each public recipe in one Just group based on the task and side-effect
  boundary. The desktop Justfile uses `help`, `build`, `apps`, `tests`,
  `debug`, `staged`, `host`, and `repos`. Keep these categories broad enough to
  find commands without turning them into per-project submenus.
- Preserve the distinction between local builds and consumers (`build` and
  `apps`), isolated session work (`debug`), staged-prefix work (`staged`), host
  installation (`host`), and repository mutations (`repos`). Put focused test
  executables and the full suite in `tests`.
- Check discoverability with `just --groups`, `just --list`, and
  `just --group <name> --list`. Groups filter listings; users still invoke the
  recipe by its normal name, for example `just --group apps --list` followed by
  `just run-about`.
- Preserve positional arguments as separate values and in their original order.
  Follow the existing Just interpolation pattern for variadic arguments, and
  use Just's quoting helper for a value inserted as one shell argument. Check
  behavior with paths containing spaces when changing argument forwarding.
- Keep environment controls explicit in comments and error messages. Do not
  silently change defaults such as rebuild, stage refresh, locale, monitor
  profile, or config selection.
- Keep session help and `--plan --json` free of build, stage, repository, and
  runtime mutations. Use `just doctor --json` for static prerequisite checks.
  Use the run ID for inspecting a session, capturing an output, or stopping it.
- Make external and session side effects explicit. Repository updates, host
  installation, publishing, stopping services, cleanup, and launching optional
  consumers belong behind clear commands or explicit arguments.
- `debug-session` starts wallpaperd as part of the session; it should not start
  a showcase or another consumer unless that consumer was explicitly passed.
  Use `plainroot-debug-session` for its runtime and isolation rules.

## Distinguish task commands from product commands

This skill covers developer-facing Just recipes and their orchestration. A
user-facing `plainroot-ctl` subcommand is product behavior: implement it in the
CLI using the typed service-client APIs and the relevant service contract, not
as a Just recipe or direct D-Bus shortcut.

After changing a workflow, review the recipe graph and diff, run
`git diff --check`, and perform only the checks required by the task and
repository instructions. Do not run an interactive desktop or service recipe
merely to inspect its definition.

For shared Meson and locale helpers, use `plainroot-script-usage` when running
commands and `plainroot-script-integration` when editing the consumer wrapper.
The shared skills live in the sibling `plainroot-skills` checkout.
