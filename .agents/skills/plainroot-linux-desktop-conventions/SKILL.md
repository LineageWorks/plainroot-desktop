---
name: plainroot-linux-desktop-conventions
description: Apply XDG and freedesktop.org Linux desktop conventions to Plainroot paths, application IDs, services, and names.
---

# Plainroot Linux Desktop Conventions

Use this skill when adding or changing Linux desktop paths, runtime files,
application launchers, D-Bus or systemd services, executable names, or
environment variables. Follow the relevant freedesktop specification first,
then apply the Plainroot naming conventions below. Linux does not have one
universal naming rule for every kind of artifact; keep formal requirements
separate from project style.

## XDG directory ownership

Use XDG environment variables and their specified defaults. Treat empty values
as unset, and ignore relative paths where the specification requires an
absolute path.

| Data kind | Base directory | Plainroot application subdirectory |
| --- | --- | --- |
| User settings and profiles | `$XDG_CONFIG_HOME` (`~/.config`) | `plainroot/<app>/` |
| Persistent user data | `$XDG_DATA_HOME` (`~/.local/share`) | `plainroot/<app>/` |
| Restart-persistent, non-portable state and logs | `$XDG_STATE_HOME` (`~/.local/state`) | `plainroot/<app>/` |
| Re-creatable cache | `$XDG_CACHE_HOME` (`~/.cache`) | `plainroot/<app>/` |
| Ephemeral sockets, locks, and runtime coordination | `$XDG_RUNTIME_DIR` (provided by the login session) | `plainroot-<app>/` |

- Keep configuration, portable or user-owned data, non-portable state, cache,
  and ephemeral runtime files in their respective locations. Do not place
  durable data in the runtime directory or treat a cache as the only copy of
  user data.
- Use the session-provided `XDG_RUNTIME_DIR` for sockets and other live
  coordination. It is user-owned, private, local, and tied to the login
  session. Do not create a substitute under `/tmp` or a persistent home
  directory without a deliberate fallback that meets the specification's
  security and cleanup requirements.
- For lookup paths, honor `XDG_DATA_DIRS` and `XDG_CONFIG_DIRS` precedence as
  defined by the owning format. Do not assume a user override and system copy
  should always be merged; define whether to override, merge, or select one.
- Use the project's shared path helper when it implements the required XDG
  behavior. Otherwise centralize fallback and validation within the project;
  do not scatter `$HOME` concatenation across call sites.
- Create only the application's own subdirectories. Preserve existing
  permissions, use private defaults for user-created configuration/state,
  and handle unavailable or unwritable locations explicitly.

## Plainroot names

- Executables, project/repository names, libraries, packages, and other
  product-level technical identifiers use the `plainroot-` prefix and
  lowercase kebab-case, for example `plainroot-wallpaperd`. Source filenames
  and generic build files follow their language and tool conventions instead.
- Environment variables use the `PLAINROOT_` prefix and uppercase snake case,
  for example `PLAINROOT_WALLPAPERD_CONFIG`.
- User data/config/state/cache paths live below a `plainroot/` namespace, then
  a lowercase kebab-case application directory, for example
  `$XDG_CONFIG_HOME/plainroot/wallpaperd/`.
- New D-Bus well-known names use the `org.plainroot` reverse-DNS namespace.
  Keep D-Bus name elements valid under the D-Bus rules; avoid hyphens in new
  D-Bus names and use the established service spelling rather than deriving a
  bus name directly from a kebab-case executable.
- Systemd unit names are a Plainroot convention, not an XDG naming rule: use
  lowercase kebab-case names such as `plainroot-wallpaperd.service` and
  `plainroot-settingsd.service`.
- Do not rename an installed or public identity as cleanup. Coordinate changes
  to executable names, D-Bus names, desktop IDs, service filenames, config
  paths, and environment variables as compatibility or migration work.

## Desktop and service integration

- Install application desktop entries in the platform's applications data
  directory. Name new application desktop files using the Desktop Entry
  Specification's reverse-DNS convention, for example
  `org.plainroot.Appearance.desktop`. Keep the reverse-DNS prefix lowercase
  and the application portion in the specified CamelCase form.
- A desktop file's ID is based on its path and filename. Avoid duplicate IDs
  across user and system data directories, and do not assume an arbitrary
  nested path produces a distinct ID.
- Name D-Bus activation files after their well-known bus name, with the
  `.service` suffix. Keep the file's `Name` value, the bus name requested by
  the service, and the activation filename consistent.
- Install systemd vendor units in the systemd user-unit directory selected by
  the build system and distribution. Keep user-owned overrides and runtime
  state in their user locations; do not write generated files into
  distribution-owned vendor directories.
- Respect the configured install prefix and standard data/config install
  directories. Do not hardcode `/usr` into runtime paths when the build system
  provides an install directory variable.

## Verify changes

Before editing, inspect existing Plainroot identities and shared path helpers
and read applicable `AGENTS.md` instructions. After editing, search the project
for stale spellings and verify that producers, consumers, installed filenames,
and documentation agree. Keep unrelated platform-specific names unchanged.

Authoritative references:

- [XDG Base Directory Specification](https://specifications.freedesktop.org/basedir/0.8/)
- [Desktop Entry Specification: file naming](https://specifications.freedesktop.org/desktop-entry/latest/file-naming.html)
- [D-Bus Specification: valid names](https://dbus.freedesktop.org/doc/dbus-specification.html#message-protocol-names)
