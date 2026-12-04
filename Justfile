set shell := ["bash", "-euo", "pipefail", "-c"]

# Locale selector for localized Desktop apps. Defaults to English; use
# `just --set locale system run-panel` to follow the session locale.
locale := ""
app_locale := if locale == "" { "en" } else { locale }
session_locale := if locale == "" { "system" } else { locale }
shared_scripts := env_var_or_default("PLAINROOT_SCRIPTS_ROOT", "plainroot-scripts")

[group("help")]
default:
    @just --list

# Inspect tools and build, stage, and display prerequisites without changing them.
[group("help")]
[positional-arguments]
doctor *args:
    @./scripts/workspace-doctor.sh "$@"

# Build all pinned Meson projects against each other's uninstalled packages.
[group("build")]
build:
    ./scripts/workspace.sh build

# Build workspace applications, libraries, and test binaries.
[group("tests")]
build-tests:
    PLAINROOT_BUILD_TESTS=true ./scripts/workspace.sh build

# Prepare the workspace and run all project tests, then report each result.
[group("tests")]
test:
    ./scripts/workspace.sh test

# List tests in a configured project. Add --json for names and suites.
[group("tests")]
[positional-arguments]
test-list *args:
    @./scripts/run-workspace-meson-tests.sh --list "$@"

# Run all tests in one built project, or select tests by name. Reuses the build.
[group("tests")]
[positional-arguments]
test-project project *tests:
    @./scripts/run-workspace-meson-tests.sh "$@"

# Verify session planning, daemon failures, and scoped capture and stop.
[group("tests")]
check-session-workflows:
    python3 tests/session-workflows.py

# Verify Plainroot selection and GTK FileChooser fallback using a private D-Bus session.
[group("tests")]
check-filechooser-portal-routing:
    ./plainroot-filechooser/tests/run_private_portal_routing_test.sh build/plainroot-filechooser/plainroot-filechooser-portal

# Verify staged portal installation routing and GTK fallback in a private D-Bus session.
[group("tests")]
check-filechooser-installed-routing:
    ./plainroot-filechooser/tests/run_installed_portal_routing_test.sh build/plainroot-filechooser

# Verify installed Auth profile enrollment, refresh, inspection, and removal.
[group("tests")]
check-auth-installed:
    bash tests/run-auth-installed.sh

# Verify enabled and explicitly disabled portal install payloads.
[group("tests")]
check-filechooser-install:
    ./plainroot-filechooser/tests/run_portal_install_test.sh build/plainroot-filechooser

# Verify Storaged's boot-time FUSE device rule was installed into the stage.
[group("tests")]
check-storaged-stage-payload:
    ./plainroot-storaged/tests/run_stage_payload_test.sh .stage

# Install the built projects into .stage/usr without touching the system.
[group("staged")]
stage:
    ./scripts/workspace.sh stage

# Install settingsd with its D-Bus activation file and both systemd user units.
[group("host")]
install-services:
    test -f .stage/usr/share/dbus-1/services/org.plainroot.Settingsd.service || { echo "Run just stage first." >&2; exit 1; }
    test -f .stage/usr/share/systemd/user/plainroot-settingsd.service || { echo "Run just stage first." >&2; exit 1; }
    test -f .stage/usr/share/systemd/user/plainroot-wallpaperd.service || { echo "Run just stage first." >&2; exit 1; }
    test -x .stage/usr/bin/plainroot-settingsd || { echo "Run just stage first." >&2; exit 1; }
    sudo install -Dm755 .stage/usr/bin/plainroot-settingsd /usr/bin/plainroot-settingsd
    sudo install -Dm644 .stage/usr/share/dbus-1/services/org.plainroot.Settingsd.service /usr/share/dbus-1/services/org.plainroot.Settingsd.service
    sudo install -Dm644 .stage/usr/share/systemd/user/plainroot-settingsd.service /usr/share/systemd/user/plainroot-settingsd.service
    sudo install -Dm644 .stage/usr/share/systemd/user/plainroot-wallpaperd.service /usr/share/systemd/user/plainroot-wallpaperd.service
    systemctl --user daemon-reload

# Reload the user systemd manager after service files change.
[group("host")]
reload-services:
    systemctl --user daemon-reload

# Build if needed, then start isolated nested Hyprland with wallpaperd.
[group("debug")]
[positional-arguments]
debug-session *args:
    @PLAINROOT_DEBUG_INVOCATION_DIR={{quote(invocation_directory())}} ./scripts/run-localized.sh {{quote(session_locale)}} "" ./scripts/debug-session.sh --prepare-workspace "$@"

# Run a consumer in a private headless Hyprland session with staged libraries.
[group("debug")]
[positional-arguments]
headless-session *args:
    @./scripts/run-localized.sh {{quote(session_locale)}} "" ./scripts/headless-session.sh --prepare-stage "$@"

# List session runs or inspect one result. Pass --json for machine output.
[group("debug")]
[positional-arguments]
session-status *args:
    @python3 ./scripts/session-result.py status "$@"

# Print the log paths retained for a session.
[group("debug")]
[positional-arguments]
session-logs *args:
    @python3 ./scripts/session-result.py logs "$@"

# Stop the named session and its processes from another terminal.
[group("debug")]
session-stop run_id:
    @python3 ./scripts/session-result.py stop {{quote(run_id)}}

# Capture a still image from a monitor in an identified debug session.
[group("debug")]
[positional-arguments]
debug-screenshot *args:
    @./scripts/capture-debug-output.sh screenshot "$@"

# Record a monitor in an identified debug session. Press Ctrl+C to stop.
[group("debug")]
[positional-arguments]
debug-record *args:
    @./scripts/capture-debug-output.sh record "$@"

# Prepare the uninstalled workspace dependencies before launching a build-tree
# executable. Set PLAINROOT_REBUILD=0 to reuse the current build.
_prepare-run:
    {{quote(shared_scripts / "bin/update-repos-if-requested")}} .
    ./scripts/workspace.sh build-if-needed

# Prepare test executables for recipes that launch a test directly.
_prepare-test:
    {{quote(shared_scripts / "bin/update-repos-if-requested")}} .
    PLAINROOT_BUILD_TESTS=true ./scripts/workspace.sh build-if-needed

# Run an application executable from the workspace build tree.
[group("apps")]
[positional-arguments]
run-about *args: _prepare-run
    ./scripts/run-workspace.sh --locale {{quote(app_locale)}} "plainroot-about/po" plainroot-about/plainroot-about "$@"

# Run the FileChooser browser with current workspace build libraries.
[group("apps")]
[positional-arguments]
run-filechooser *args: _prepare-run
    ./scripts/run-workspace.sh --locale {{quote(app_locale)}} "plainroot-filechooser/po" plainroot-filechooser/plainroot-filechooser-browser "$@"

[group("apps")]
[positional-arguments]
run-appearance *args: _prepare-run
    ./scripts/run-workspace.sh --locale {{quote(app_locale)}} "plainroot-appearance/po" plainroot-appearance/plainroot-appearance "$@"

# Run Settingsd on the caller’s D-Bus session. Use staged-session for isolation.
[group("apps")]
[positional-arguments]
run-settingsd *args: _prepare-run
    ./scripts/run-workspace.sh plainroot-settingsd/plainroot-settingsd "$@"

# Run the notification daemon on the caller’s D-Bus session.
[group("apps")]
[positional-arguments]
run-notificationsd *args: _prepare-run
    ./scripts/run-workspace.sh --locale {{quote(app_locale)}} "plainroot-notifications/po" plainroot-notifications/plainroot-notificationsd "$@"

[group("apps")]
[positional-arguments]
run-notify *args: _prepare-run
    ./scripts/run-workspace.sh --locale {{quote(app_locale)}} "plainroot-notifications/po" plainroot-notifications/plainroot-notify "$@"

# Run the user-facing command-line client from the workspace build tree.
[group("apps")]
[positional-arguments]
run-ctl *args: _prepare-run
    ./scripts/run-workspace.sh --locale {{quote(app_locale)}} "plainroot-cli/po" plainroot-cli/plainroot-ctl "$@"

# Run the optional agent-side memory client from its sibling checkout.
[group("tools")]
[positional-arguments]
memory *args:
    ./scripts/run-agent-memory.sh "$@"

[group("apps")]
[positional-arguments]
run-wallpaperd *args: _prepare-run
    ./scripts/run-workspace.sh plainroot-wallpaperd/plainroot-wallpaperd "$@"

[group("apps")]
[positional-arguments]
run-visualizer-overlay *args: _prepare-run
    ./scripts/run-workspace.sh plainroot-plugins/plainroot-audio-visualizer-overlay "$@"

[group("apps")]
[positional-arguments]
run-pluginsd *args: _prepare-run
    ./scripts/run-workspace.sh --locale {{quote(app_locale)}} "plainroot-plugins/po" plainroot-plugins/plainroot-pluginsd "$@"

alias run-plugins := run-pluginsd

# Run the Lua-authored system monitor with the workspace libraries.
[group("apps")]
[positional-arguments]
run-system-monitor *args: _prepare-run
    ./scripts/run-workspace.sh --locale {{quote(app_locale)}} "plainroot-system-monitor/po" plainroot-system-monitor/plainroot-system-monitor "$@"

# Run the top status bar with its optional monitor configuration.
[group("apps")]
[positional-arguments]
run-panel *args: _prepare-run
    ./scripts/run-workspace.sh --locale {{quote(app_locale)}} "plainroot-panel/po" plainroot-panel/plainroot-panel "$@"

# Open or control the workspace launcher.
[group("apps")]
[positional-arguments]
run-launcher *args: _prepare-run
    ./scripts/run-workspace.sh --locale {{quote(app_locale)}} "plainroot-launcher/po" plainroot-launcher/plainroot-launcher "$@"

# Run the settings preservation and rollback checks with temporary settings.
[group("tests")]
run-settingsd-test-settings: _prepare-test
    ./scripts/run-workspace-meson-tests.sh plainroot-settingsd 'settings preservation and rollback'

[group("tests")]
[positional-arguments]
run-wallpaperd-config-tests *args: _prepare-test
    ./scripts/run-workspace.sh plainroot-wallpaperd/plainroot-wallpaperd-config-tests "$@"

# Run the registered plugin loader cases, or pass a module path for debugging.
[group("tests")]
[positional-arguments]
run-plugins-loader-tests *args: _prepare-test
    if (($#)); then ./scripts/run-workspace.sh plainroot-plugins/plainroot-plugins-plugin-loader-tests "$@"; \
    else ./scripts/run-workspace-meson-tests.sh plainroot-plugins 'plugin loader' 'sound visualizer *'; fi

alias run-wallpaperd-plugin-loader-tests := run-plugins-loader-tests

[group("tests")]
[positional-arguments]
run-wallpaperd-scene-tests *args: _prepare-test
    ./scripts/run-workspace.sh plainroot-wallpaperd/plainroot-wallpaperd-scene-tests "$@"

# Optionally update repositories and build; refresh the stage before running.
[group("staged")]
[positional-arguments]
run-staged *args:
    ./scripts/run-localized.sh {{quote(session_locale)}} "" ./scripts/run-staged.sh "$@"

# Run a staged program with the desktop daemons on a private D-Bus session.
[group("staged")]
[positional-arguments]
run-staged-session *args:
    @./scripts/run-localized.sh {{quote(session_locale)}} "" ./scripts/run-staged-session.sh "$@"

# Open a shell that keeps the private staged session and its daemons alive.
[group("staged")]
[positional-arguments]
staged-session *options:
    @./scripts/run-localized.sh {{quote(session_locale)}} "" ./scripts/run-staged-session.sh "$@" -- bash

# Open a shell or run a command in the active staged session.
[group("staged")]
[positional-arguments]
attach-staged-session *args:
    ./scripts/run-localized.sh {{quote(session_locale)}} "" ./scripts/attach-staged-session.sh "$@"

# Open Firefox with the persistent development profile on the staged session bus.
[group("staged")]
[positional-arguments]
run-staged-firefox *urls:
    ./scripts/run-localized.sh {{quote(session_locale)}} "" ./scripts/run-staged-firefox.sh "$@"

# Open a private staged session with Plainroot selected for FileChooser tests.
[group("staged")]
[positional-arguments]
staged-filechooser-session *options:
    PLAINROOT_STAGED_FILECHOOSER=1 ./scripts/run-localized.sh {{quote(session_locale)}} "" ./scripts/run-staged-session.sh "$@" -- bash

# Stop the staged session and its child processes from another terminal.
[group("staged")]
stop-staged-session:
    ./scripts/stop-staged-session.sh

# Update submodules to their configured branches; review and commit the pins.
[group("repos")]
update:
    git submodule update --remote --merge

# Show submodule pins, worktree changes, and configured upstream status.
[group("repos")]
status:
    {{quote(shared_scripts / "bin/workspace-repos")}} . status

# Preflight first-party branches, then push components before publishing pins.
[group("repos")]
push:
    {{quote(shared_scripts / "bin/workspace-repos")}} . push plainroot-scripts
