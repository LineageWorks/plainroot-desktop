# plainroot-desktop

`plainroot-desktop` owns PlainrootDE services, system applications, session
tools, and the default desktop stage. Reusable libraries live in the sibling
`plainroot-api` root. Calculator, Editor, RSS, and Terminal live in
`plainroot-desktop-consumers`; Billiards lives in
`plainroot-desktop-consumers-extra`.

Toolkit uses GIO (`libgio-2.0`, pkg-config module `gio-2.0`) for asynchronous
XDG portal requests. Desktop applications that link Toolkit inherit this runtime
dependency. The workspace dependency audit checks for unresolved libraries and
json-glib. Storage and network components keep their GIO-free runtime checks.

## Checkout

```sh
git clone --recurse-submodules https://github.com/LineageWorks/plainroot-desktop.git
cd plainroot-desktop
```

The API root is required beside Desktop. Consumer roots are separate checkouts
and are needed when reviewing their applications or launching them from the
debug session:

```sh
git clone --recurse-submodules https://github.com/LineageWorks/plainroot-api.git ../plainroot-api
git clone --recurse-submodules https://github.com/LineageWorks/plainroot-desktop-consumers.git ../plainroot-desktop-consumers
git clone --recurse-submodules https://github.com/LineageWorks/plainroot-desktop-consumers-extra.git ../plainroot-desktop-consumers-extra
```

Components tracked as submodules can also be cloned and developed independently.

Project-family roadmaps live in the private `plainroot-docs` repository.
Maintainers with access can clone it from the Desktop root to follow the
roadmap links in this README:

```sh
git clone https://github.com/LineageWorks/plainroot-docs.git plainroot-docs
```

Workspace recipes use the pinned `plainroot-scripts/` submodule. The recursive
clone above initializes it. In an existing clone, run
`git submodule update --init plainroot-scripts` from the Desktop root.
Desktop passes this same scripts checkout to the API build. Set
`PLAINROOT_SCRIPTS_ROOT` to use another checkout for development.

## Tasks

```sh
just              # list available tasks
just build        # build Desktop-owned projects and API dependencies
just build-tests  # also compile test binaries
just test         # prepare the workspace and report each project's test result
just test-list PROJECT [--json] # list tests from the existing Meson build
just test-project PROJECT [TEST...] # run focused tests without rebuilding
just stage        # install to .stage/usr without sudo or system changes
just debug-session [--monitors COUNT] [--phone | --tablet | --laptop | --phone-size WxH | --tablet-size WxH | --laptop-size WxH] [--orientation portrait|landscape] [--special-workspace NAME] [-- APP [ARGS...]] # nested consumer review
just headless-session [OPTIONS] -- PROGRAM [ARGS...] # run on an isolated headless compositor
just doctor --json # inspect local prerequisites
just session-status [--json] [RUN_ID] # inspect active and retained session results
just session-logs RUN_ID # list the paths to retained logs
just session-stop RUN_ID # stop this session from another terminal
just debug-screenshot --session RUN_ID MONITOR [DELAY_SECONDS]
just debug-record --session RUN_ID MONITOR
just run-about     # run the About application
just run-appearance # run the appearance application
just run-ctl --help # show PlainrootDE command-line client usage
just run-settingsd # run the settings service in the foreground
just run-wallpaperd [ARGS...] # run wallpaperd with the supplied options
just run-pluginsd --run # run the desktop Clock, Weather, and Sound Visualizer widgets
just run-visualizer-overlay # run the separate audio overlay from plainroot-plugins
just run-panel   # build workspace if needed, then run the black panel
just run-staged PROGRAM [ARGS...] # build, stage, then run
just run-staged-session [OPTIONS] PROGRAM [ARGS...] # run with the staged session daemons
just staged-session [OPTIONS] # open a shell in a persistent staged session
just attach-staged-session [PROGRAM [ARGS...]] # join the active staged session
just run-staged-firefox [URL...] # open Firefox with the staged development profile
just stop-staged-session # stop it from another terminal
just status       # show pins, branches, and worktree changes
just update       # update submodules to their configured branches
just push         # preflight and push first-party branches, then workspace pins
```

Recipes are grouped by workflow. Use `just --groups` to see the categories or
`just --group apps --list` to browse one category; groups only filter listings,
so invoke a recipe by its usual name, such as `just run-about`.

Consumer application build and run recipes live in the
[`plainroot-desktop-consumers`](../plainroot-desktop-consumers/README.md) root.
The separate [`plainroot-desktop-consumers-extra`](../plainroot-desktop-consumers-extra/README.md)
root owns Billiards. Plainroot Terminal uses libghostty-vt; see its build
instructions in the Consumers checkout.

### Agent and automation workflow

Use `just --list` to find a recipe and `just --show RECIPE` to inspect its entry
point. Before running a session, inspect the resolved plan:

```sh
just doctor --json
just debug-session --plan --json --phone --orientation landscape
just headless-session --plan --json --existing-only --require-daemon settingsd -- plainroot-about
just run-staged-session --plan --json --existing-only --daemons none -- plainroot-about
```

Help, plans, and doctor leave the build, stage, and repository untouched.
Plans show the effective preparation actions and resolved executable. Doctor
reports static prerequisites. Actual compositor support is determined at launch.
`--existing-only` forbids builds, stage refreshes, and repository updates. It uses
the workspace build for nested sessions and the existing prefix for staged and
headless sessions. `--require-daemon NAME` selects a daemon and fails startup if
it cannot become ready. Later options that disable a required daemon are invalid.
Agent debug sessions and headless sessions give applications a private `HOME`
inside the session's artifact directory. This covers settings and exports that
use home-relative paths outside XDG directories.

When runtime startup begins, the launcher prints a run ID and artifact path.
Use `just session-status --json RUN_ID` for its versioned result, including
startup readiness by daemon, the exit code, and the artifact directory.
`just session-logs RUN_ID` prints the available log paths. The registry defaults
to `$HOME/plainroot-debug-data/sessions` and can be isolated with
`PLAINROOT_SESSION_REGISTRY`. Headless artifacts keep their separate
`$HOME/plainroot-debug-data/headless-sessions` directory. Set
`PLAINROOT_HEADLESS_ARTIFACT_ROOT` to choose another one.

For a focused Desktop change, prepare test binaries with `just build-tests`,
then use this root's `just test-list PROJECT` and `just test-project PROJECT
[TEST...]` recipes. API tests belong to the API root; for example:

```sh
cd ../plainroot-api
just build-tests
just test-list plainroot-ui
just test-project plainroot-ui "UI layout containers"
```

Both focused runners reuse their existing build tree. `just test` in either
root runs that root's broader suite and reports per-project outcomes.

Select a language with `just --set locale he run-filechooser` or
`just --set locale de run-staged plainroot-ctl --help`. The selectors are
`system`, `en`, `de`, `ru`, `ar`, and `he`. Direct app recipes default to
English. Debug, headless, and staged sessions inherit the caller's locale by
default. Consumer applications select their
locale in the Consumers root, for example `just --set locale ru run-editor`.
The toolkit showcase uses `just --set locale ru run-showcase` from the API root;
use `system` there to follow the session locale.

With the `plainroot-launcher` checkout present, use
`just --set locale en run-launcher --toggle` to open or close the build-tree
launcher. Desktop also includes that checkout in the staged prefix. A
Hyprland binding can call `scripts/attach-staged-session.sh plainroot-launcher
--toggle` to use the active staged session.

RSS lives in the Consumers root. It requires libxml2, SQLite, FriBidi, and GLib
development packages, and consumes the Notifications client library from this
Desktop root. See the Plainroot RSS README in the Consumers checkout for feed
and tray behavior.

Plainroot Notifications uses libxml2 for body markup, SQLite for retained
notifications, and libcanberra for themed and file-based sounds. See the
[freedesktop coverage plan](plainroot-notifications/SPEC-COVERAGE.md).

Plainroot Editor is a keyboard-first consumer application built in the Consumers
root. Its profiling tools remain alongside it there. The production document
path remains capped at 64 MiB; keep the cap until the documented memory,
responsiveness, long-line, and save-conflict profile passes.

`plainroot-cli` provides `plainroot-ctl` for supported typed settings-service
operations, including theme preferences and per-output wallpapers. It uses
`plainroot-settings-client` rather than issuing D-Bus calls directly. The
[CLI and consumer integration roadmap](plainroot-docs/plainroot-cli-roadmap.md)
records the command ownership model, JSON contract, and Appearance integration
plan.

Plainroot Billiards is a large-scale `plainroot-toolkit-lua` example owned by
the Consumers Extra root. Desktop's default build and stage do not include it.

Use `just --group tests --list` to browse focused checks. The Settingsd recipes
use Meson’s isolated test environment. The plugin loader and Vulkan shape
frame recipes run their registered cases when called without arguments.
`just test` runs the workspace Meson suites and integration checks.

Meson remains the build system for each project. Each aggregate root keeps its
own `build/` directory. Desktop and consumer builds use the API root's
build-tree pkg-config metadata, so shared libraries do not need to be installed
between builds.
`just build`, `just test`, and `just stage` use the checked-out Desktop and API
component revisions without fetching. Run tasks also use checked-out revisions
by default. Set `PLAINROOT_UPDATE_REPOS=1` when invoking a run task to advance
Desktop submodules before building and launching. Update API components from
the API root and consumer components from their owning root.

Ordinary builds exclude test binaries. Use `just build-tests` or
`PLAINROOT_BUILD_TESTS=true just build` to compile them. `just test` builds test
binaries before running the suites. With a configured tree and
`PLAINROOT_REBUILD=0`, test recipes reuse existing test binaries. Prepare those
with `just build-tests` first.
`just test-list` can still list registered tests from a production build.

Standalone Meson projects use `-Dbuild_tests=true` to include test binaries
in `meson compile`. Meson can also build declared test dependencies on demand
with `meson test`.

Run tasks build the workspace by default. Set `PLAINROOT_REBUILD=0` to make the
workspace build optional and reuse an existing complete build; if the build
tree is missing or incomplete, it is built automatically. For example,
`PLAINROOT_REBUILD=0 just debug-session` skips the Desktop build when all
Desktop project build directories are configured. `just debug-session` uses
the same conditional build preparation, so this setting also reuses a complete
Desktop build tree there. Editor and Calculator shortcuts are enabled when
their executables exist under the Consumers build tree. The
staged run still refreshes `.stage/usr` from those build outputs. Set
`PLAINROOT_REBUILD=1` to explicitly build the workspace before a run task. For
`run-staged`, set `PLAINROOT_STAGE=0` to skip
refreshing `.stage/usr` and reuse its current contents; the staged prefix must
already exist. `PLAINROOT_STAGE=1` (the default) refreshes it from the workspace
build outputs. The refresh replaces the generated install prefix and updates
`.stage/etc/plainroot/panels.lua`. Other staged configuration files remain in
place. Use a different stage root for a separate install.

Bare `plainroot-*` program names resolve under the staged prefix. Other
programs such as `qalculate-gtk` can still resolve through the host PATH.
For a native executable passed to the staged runner, Plainroot shared
libraries must resolve from the stage. External dependencies still use the
system loader paths. To run a consumer against workspace build libraries, run
its `run-*` recipe from the owning Consumers root. Desktop daemon recipes use
the caller's D-Bus session.

Use `just run-staged-session PROGRAM [ARGS...]` to run a program with the staged
daemons on a private D-Bus session. Use `just staged-session` to keep the session
open in a shell. Both commands share temporary XDG directories and a keyfile
GSettings backend with the daemons, so GTK apps can read Appearance's selected
theme. Restart GTK apps that do not support live theme updates.

Settingsd starts first. When present in the stage, Notificationsd, Networkd,
and Storaged in `--session` mode start next. Networkd uses a private mountpoint
directory. Actual SFTP mounts still require a user systemd manager on its bus.
With a Wayland connection, the session also starts Wallpaperd, Pluginsd, and
the FileChooser backend. Pluginsd launches the audio visualizer worker when
the widget is present in its layout. Open the panel manually if needed. The
FileChooser broker routing is still opt-in through `just staged-filechooser-session`.
This recipe requires `xdg-desktop-portal`. Installing `xdg-desktop-portal-gtk`
also makes the GTK fallback available.

Use `just staged-session --help` to list the daemon options. All seven are
selected by default. Options apply from left to right:

```sh
just staged-session --disable-daemon wallpaperd --disable-daemon pluginsd
just staged-session --daemons settingsd,notificationsd
just staged-session --daemons none --enable-daemon networkd
just run-staged-session --daemons settingsd -- plainroot-appearance --debug
```

Set `PLAINROOT_STAGED_DAEMONS` to choose the initial list, including `all` and
`none`. Disabled daemons are skipped at startup and are excluded from automatic
D-Bus activation on the private bus. `just attach-staged-session` also works with
`--daemons none`. FileChooser routing requires `filechooser` in the selected list.

The graphical daemons draw on the connected Wayland display. For a separate
compositor, use `just debug-session` and run the staged session inside it.
Each daemon writes a log in the session artifact directory. Logs remain
available by run ID after the temporary XDG directories are removed.

Open Appearance from the staged shell to update the running wallpaper:

```sh
plainroot-appearance --debug
```

Wallpaperd reads each output's saved image, color, and brightness-reactivity
state from Settingsd. An unassigned output is black. The legacy Lua file is read
only by the explicit `plainroot-wallpaperd-migrate` utility.

From another terminal, use `just attach-staged-session` to open a shell in the
active session, or `just attach-staged-session plainroot-appearance` to run a
single program. It reuses the private Settingsd, temporary settings, and staged
libraries. The original session owns their lifetime. If you started it before
the attach command was added, restart it once to make it attachable.

Set `PLAINROOT_REBUILD=0 PLAINROOT_STAGE=0` before `just staged-session` to reuse
the existing build and stage. To stop the session, exit the original shell or
run `just stop-staged-session` from another terminal. It signals the launcher
and its children, then the runner removes its temporary bus and settings data.
Attached shells exit independently.

Run `just run-staged-firefox` in the staged shell to open Firefox's extension
debugging page. The profile persists under the host data directory at
`plainroot/firefox-dev`. Web links from RSS and Weather open in this same
profile inside the staged session. To use another development profile, export
`PLAINROOT_FIREFOX_DEV_PROFILE` in the staged shell before starting the apps.
Pass URLs to the recipe to open them directly in staged Firefox, which can run
alongside the host browser. Load temporary add-ons from the debugging page and
reload them after Firefox exits.

`just debug-session` prepares the workspace build (building by default, or
reusing it with `PLAINROOT_REBUILD=0`) and starts Hyprland nested inside the
current Wayland session, using `config/hyprland-debug.lua` without loading the
normal user config. Run it from a terminal inside the host Wayland session; the
debug compositor appears as a separate window. The nested output is fixed at
scale 1.0, independent of the host compositor's scale. The startup summary
prints both the Hyprland config path and the scale. Wallpaperd starts without
Lua configuration and uses Settingsd assignments, with black for unassigned
outputs. A consumer command after `--` runs the executable you name (for
example, a build-tree or staged binary).

On a Hyprland host, agents launch nested sessions with
`just debug-session --agent-project plainroot-editor` (substitute the project
under review). Each session opens in a hidden special workspace. Its button
in the host Plainroot Panel shows the project and a session-specific number.
Click it to inspect the session and click again to return. Closing the session
removes its button. Codex launches select this mode automatically, using the
Plainroot executable name or the invoking repository. Set
`PLAINROOT_DEBUG_PROJECT` for wrappers that launch a helper or test program.

Both `just debug-session` and `just headless-session` accept `--daemons`,
`--enable-daemon`, and `--disable-daemon`. The nested session selects Settingsd
and Wallpaperd by default. The headless session selects Settingsd. The daemon
names and `all` and `none` work the same way as in `just staged-session`.
The nested session uses workspace builds, and the headless session uses the
staged prefix. Both suppress automatic D-Bus activation for disabled daemons.

```sh
just debug-session --disable-daemon wallpaperd --enable-daemon pluginsd
just debug-session --daemons all
just headless-session --daemons none -- /usr/bin/true
```

`PLAINROOT_DEBUG_DAEMONS` and `PLAINROOT_HEADLESS_DAEMONS` set the respective
starting lists. The legacy `PLAINROOT_DEBUG_SKIP_WALLPAPERD=1` removes Wallpaperd
before command-line overrides are applied.

Pass `--monitors COUNT` to set
the total monitor count from 1 to 8; the nested display is the first monitor,
and any additional monitors are created as 1920x1080 headless outputs named
`plainroot-debug-2`, `plainroot-debug-3`, and so on. For example,
`just debug-session --monitors 3` starts the nested display plus two virtual
monitors. `just debug-session --phone` uses a 390x844 native mode and host
window; `just debug-session --tablet` uses 768x1024; `just debug-session --laptop`
uses 1366x768. Phone and tablet presets default to portrait; laptop defaults to
landscape. Add `--orientation landscape` or `portrait` to rotate the nested
monitor without changing its native mode or host-window dimensions. For example,
`just debug-session --phone --orientation landscape` keeps a 390x844 mode and
host window while exposing an 844x390 logical render area. With a custom size,
`--phone-size 412x915 --orientation landscape` keeps the 412x915 mode and renders
at 915x412 logical units. The startup summary reports both dimensions.
Use `just debug-session --special-workspace plainroot-debug` to open the nested
window in that named special workspace on the host Hyprland session. This
option also works with device profiles. Pass a command after `--` to launch
a consumer automatically, for example:

```sh
just debug-session --phone --orientation portrait -- ../plainroot-api/build/plainroot-toolkit/plainroot-toolkit-showcase
```

Consumer output is saved to `consumer.log` in the session artifact directory. The host
Hyprland session floats and sizes only the nested
compositor window. Choose one profile per session. Device profiles
require a Hyprland host. When rotated, clients can read the unchanged native mode
from `wl_output`; Plainroot Wayland output snapshots expose native pixel size and
transformed logical size separately, along with the output transform.
Profiles do not emulate device pixel density or touch hardware. If `--monitors`
is also supplied, its count includes the nested display and any additional
monitors are 1920x1080 headless outputs.

The UI layout-container test checks a single adaptive widget tree at the phone,
tablet, and laptop reference sizes in both orientations. From the API root, run
`meson test -C build/plainroot-ui --print-errorlogs 'UI layout containers'`;
`cd ../plainroot-api && just test` runs it with the rest of the API suite.

The session uses its own Wayland runtime
directory, XDG config/data/cache/state directories, D-Bus session, settings
database, and in-memory GSettings backend. Its private D-Bus configuration does
not activate the host desktop portal services. Hyprland's systemd environment
import, session target, and readiness notification are disabled. The launcher also
sets `LIBSEAT_BACKEND=none`: with libseat 0.9.1, this makes seat creation fail,
so Aquamarine skips its optional DRM/session backend. The nested compositor
gets display and input only through the host Wayland socket. These checks
intentionally make the recipe fail outside a Wayland session.
The runtime path stays short enough for Hyprland's Unix-domain IPC socket.
Set `PLAINROOT_DEBUG_RUNTIME_BASE=/tmp` when the host runtime directory is not
writable; this relocates only the nested session's private runtime while the
parent Wayland and PipeWire connections keep using the host runtime.
On exit, the Hyprland log is saved to `hyprland.log` in that run’s artifact directory.

From a terminal inside that debug session, capture or record a specific output:

```sh
just debug-screenshot plainroot-debug-2
just debug-screenshot plainroot-debug-2 0.75
just debug-record plainroot-debug-2
```

Screenshots accept an optional delay in seconds (default `0`), including
fractional values such as `0.75`, useful for capturing transient UI. Both
recipes save timestamped files under the run’s `captures/` directory. From
another terminal, pass `--session RUN_ID` to select a ready nested or headless
session. Press `Ctrl+C` to stop recording. The tools are `grim` and
`wf-recorder` respectively.

The small config disables animations, blur, and shadows. The graphical daemons
start after the nested compositor configures its outputs.
`ALT + SUPER + RETURN` opens the configured terminal and
`ALT + SUPER + A` opens the build-tree `plainroot-appearance`.
`ALT + SUPER + 1..9` switches workspaces, `ALT + SUPER + LEFT/RIGHT` moves
between adjacent workspaces, and adding `SHIFT` to a number shortcut moves the
focused window to that workspace. `ALT + SUPER + SHIFT + Q` exits the debug
session. The wallpaper daemon is stopped when the debug compositor exits. Set
`HYPRLAND_BIN` to select a locally built compositor, for example:

```sh
HYPRLAND_BIN=/mnt/store/myos/Hyprland/auto-build/Hyprland just debug-session
```

Wallpaperd does not load a Lua file. Use `plainroot-wallpaperd-migrate` to
inspect or import a legacy config during migration. The toolkit showcase can
be run from a terminal inside the debug session with `just --directory
../plainroot-api run-showcase`. It uses the API build-tree libraries, so no
stage or reinstall is needed while developing.
`just stage` remains
available for a later staged-install workflow and writes under `.stage/usr`
without replacing system packages. Run `just run-staged PROGRAM [ARGS...]` to
build the workspace, refresh the staged prefix, then launch with staged
libraries. The update, rebuild, and staging steps can each be controlled with
their environment options described above.

Set `PLAINROOT_BUILD_ROOT`, `PLAINROOT_BUILD_TYPE`, `PLAINROOT_BUILD_JOBS`,
`PLAINROOT_PREFIX`, or `PLAINROOT_STAGE_ROOT` to override the corresponding local
defaults. `PLAINROOT_UPDATE_REPOS=1` updates component worktrees before
`debug-session` or `run-staged`; review and commit the resulting gitlink changes
when the updated set is ready. Use `just update` to advance component
worktrees without building and launching a program.

## Desktop components

Desktop submodules include desktop services and applications. Shared APIs are
pinned and built from `../plainroot-api`.
`plainroot-panel` provides a themed status bar on each enabled
output, with volume and mute controls for the default audio output and input.
The [status bar roadmap](plainroot-docs/plainroot-panel-roadmap.md) defines its
fixed desktop layout. [PlainrootDE notifications](plainroot-notifications/README.md)
provides the freedesktop notification daemon and the `plainroot-notify` command.
The API root builds
`plainroot-system-info` for read-only host metrics, `plainroot-audio-visualizer` for renderer-neutral audio
visualization, `plainroot-graph` for renderer-neutral graph coordinates and
layouts, and `plainroot-canvas-lua` for reusable Lua-driven 2D views. The build
order places each library before its consumers. The shared
[`plainroot-image`](../plainroot-api/plainroot-image/README.md) library decodes images into owned,
renderer-neutral straight-alpha RGBA8 buffers. It supports PNG, JPEG, GIF, BMP,
WebP, JPEG XL, TIFF, static SVG, ICO/ICNS, AVIF, HEIF/HEIC, Camera RAW, JPEG
2000, TGA, Netpbm, OpenEXR, and Radiance HDR. Its
[support roadmap](plainroot-docs/plainroot-image-roadmap.md) documents format
profiles, limits, and codec dependencies.
The [`plainroot-state`](../plainroot-api/plainroot-state/README.md) project
introduces the standalone application-state layer; its
[roadmap](plainroot-docs/plainroot-state-roadmap.md) records the transaction,
notification, and integration plan. The
[`plainroot-validation`](../plainroot-api/plainroot-validation/README.md) project provides a
standalone validation library with a versioned C API, a C++ wrapper, structured
reports, typed numeric ranges, finite checks, locale-independent parsers, and a
CLI example. It also provides UTF-8 text rules, ASCII email syntax screening,
bounded RE2 pattern matching, and immutable numeric and text rule factories.
CLI and application command integration remains on its
[roadmap](plainroot-docs/plainroot-validation-roadmap.md).
`../plainroot-api/third_party/md4c` pins the upstream Markdown parser required
by `plainroot-ui-mdviewer`.

## License

Copyright © 2026 Alexei Nasra. This project is licensed under the GNU General Public License, version 3 or any later version. See [LICENSE](LICENSE).
