#!/usr/bin/env python3
"""Exercise workflow isolation and record handling without a real compositor."""

import json
import os
from pathlib import Path
import subprocess
import tempfile
import time
import unittest

WORKSPACE = Path(__file__).resolve().parents[1]


class SessionWorkflows(unittest.TestCase):
    def setUp(self):
        # Unix socket paths must fit the kernel's short sockaddr_un limit.
        self.root = Path(self.enterContext(tempfile.TemporaryDirectory(prefix="p", dir="/tmp")))
        self.stage = self.root / "stage" / "usr" / "bin"
        self.stage.mkdir(parents=True)
        self.programs = self.root / "bin"
        self.programs.mkdir()
        self.runtime = self.root / "runtime"
        self.runtime.mkdir(mode=0o700)
        self.env = {
            key: value for key, value in os.environ.items()
            if key == "PLAINROOT_SCRIPTS_ROOT" or (
                not key.startswith(("PLAINROOT_", "HYPRLAND_", "WAYLAND_", "DBUS_"))
                and key != "DISPLAY"
            )
        }
        self.env.update(
            PATH=f'{self.programs}:{self.env["PATH"]}',
            XDG_RUNTIME_DIR=str(self.runtime),
            PLAINROOT_STAGE_ROOT=str(self.stage.parents[1]),
            PLAINROOT_BUILD_ROOT=str(self.root / "unbuilt"),
            PLAINROOT_SESSION_REGISTRY=str(self.root / "sessions"),
            PLAINROOT_HEADLESS_ARTIFACT_ROOT=str(self.root / "headless"),
        )

    def just(self, *args, check=True):
        return subprocess.run(["just", *args], cwd=WORKSPACE, env=self.env,
                              capture_output=True, text=True, check=check, timeout=15)

    def runs(self):
        return json.loads(self.just("session-status", "--json").stdout)

    def fake(self, path, contents):
        path.write_text(contents)
        path.chmod(0o700)

    def test_preflight_does_not_prepare_either_tree(self):
        # A regression must fail the test before Git can touch worktrees.
        self.fake(self.programs / "git", "#!/bin/sh\nexit 99\n")
        self.env["PLAINROOT_UPDATE_REPOS"] = "1"
        for command in ("debug-session", "headless-session", "run-staged-session"):
            self.assertIn("--existing-only", self.just(command, "--help").stdout)
        plan = json.loads(self.just("headless-session", "--plan", "--json",
                                    "--existing-only", "--", "/usr/bin/true").stdout)
        self.assertEqual(plan["build_action"], "unused")
        self.assertEqual(plan["stage_action"], "reuse")
        self.assertEqual(plan["repositories"], "none")
        self.assertFalse((self.root / "unbuilt").exists())
        self.assertFalse((self.root / "sessions").exists())
        self.assertEqual(list(self.stage.iterdir()), [])

    def test_debug_session_plans_special_workspace_with_device_profile(self):
        plan = json.loads(self.just("debug-session", "--plan", "--json",
                                    "--special-workspace", "plainroot-debug",
                                    "--phone", "--orientation", "landscape").stdout)
        self.assertEqual(plan["special_workspace"], "plainroot-debug")
        self.assertEqual(plan["host_workspace"], "special:plainroot-debug")
        self.assertEqual(plan["logical_size"], "844x390")
        self.assertEqual(plan["host_window_action"], "float-and-resize")
        standalone = json.loads(self.just("debug-session", "--plan", "--json",
                                          "--special-workspace=plainroot-debug").stdout)
        self.assertEqual(standalone["host_window_action"], "special-workspace")
        self.assertFalse((self.root / "sessions").exists())
        invalid = self.just("debug-session", "--plan",
                            "--special-workspace=invalid'name", check=False)
        self.assertEqual(invalid.returncode, 2)
        self.assertIn("special workspace name", invalid.stderr)

    def test_agent_workspace_plans(self):
        for key in ("CODEX_THREAD_ID", "CODEX_SESSION_ID", "PLAINROOT_DEBUG_PROJECT"):
            self.env.pop(key, None)

        def workspace(*args):
            return json.loads(self.just("debug-session", "--plan", "--json", *args).stdout)["host_workspace"]

        self.assertIsNone(workspace())
        self.assertRegex(workspace("--agent-project", "Widget Review"), r"^special:plainroot-debug-Widget-Review-\d+$")
        self.env["CODEX_THREAD_ID"] = "test"
        first = workspace("--", "/tmp/plainroot-editor")
        self.assertRegex(first, r"^special:plainroot-debug-plainroot-editor-\d+$")
        self.assertNotEqual(first, workspace("--", "/tmp/plainroot-editor"))
        self.assertFalse((self.root / "sessions").exists())

    def test_existing_session_requires_api_build(self):
        api_build = self.root / "missing-api"
        self.env["PLAINROOT_API_BUILD_ROOT"] = str(api_build)
        plan = json.loads(self.just("debug-session", "--existing-only", "--plan", "--json").stdout)
        self.assertEqual(plan["build_action"], "missing")
        self.assertEqual(plan["first_unconfigured_project"], str(api_build / "plainroot-core"))
        doctor = json.loads(self.just("doctor", "--json").stdout)
        self.assertFalse(doctor["build_configured"])
        self.assertEqual(doctor["first_unconfigured_project"], plan["first_unconfigured_project"])
        self.assertFalse(api_build.exists())

    def test_failed_required_daemon_retains_log(self):
        run = self.just("run-staged-session", "--existing-only", "--daemons", "none",
                        "--require-daemon", "settingsd", "--", "/usr/bin/true", check=False)
        self.assertEqual(run.returncode, 1, run.stderr)
        result, = self.runs()
        self.assertEqual((result["status"], result["exit_code"]), ("failed", 1))
        settingsd = result["daemons"]["settingsd"]
        self.assertEqual(settingsd["status"], "missing")
        self.assertIn(settingsd["log"], self.just("session-logs", result["run_id"]).stdout)
        self.assertEqual(result["daemons"]["wallpaperd"]["status"], "disabled")
        self.assertFalse((self.root / "unbuilt").exists())

    def test_staged_session_waits_for_private_runtime_cleanup(self):
        attempted = self.root / "cleanup-attempts"
        self.env["TEST_CLEANUP_ATTEMPTS"] = str(attempted)
        self.fake(self.programs / "rm", """#!/bin/bash
set -eu
if [[ $1 == -rf && ${!#} == "${XDG_CONFIG_HOME%/config}" ]]; then
    if [[ ! -f "$TEST_CLEANUP_ATTEMPTS" ]]; then
        printf 'busy\n' > "$TEST_CLEANUP_ATTEMPTS"
        printf 'rm: private document portal mount is busy\n' >&2
        exit 1
    fi
    test "$2" = --one-file-system
    printf 'retry\n' >> "$TEST_CLEANUP_ATTEMPTS"
fi
exec /usr/bin/rm "$@"
""")
        run = self.just("run-staged-session", "--existing-only", "--daemons", "none",
                        "--", "/usr/bin/true", check=False)
        self.assertEqual(run.returncode, 0, run.stderr)
        self.assertEqual(attempted.read_text().splitlines(), ["busy", "retry"])
        self.assertEqual(list(self.runtime.glob("pr.*")), [])
        result, = self.runs()
        self.assertEqual((result["status"], result["exit_code"]), ("stopped", 0))

    def test_capture_and_stop_target_the_identified_headless_session(self):
        self.fake(self.programs / "Hyprland", """#!/usr/bin/env python3
import os
import signal
import socket
from pathlib import Path

assert "WAYLAND_DISPLAY" not in os.environ
home = Path(os.environ["HOME"])
assert home.is_dir() and home.parent == Path(os.environ["XDG_CONFIG_HOME"]).parent
assert home.name == "home" and home.stat().st_mode & 0o777 == 0o700
runtime = Path(os.environ["XDG_RUNTIME_DIR"])
ipc = runtime / "hypr" / "fixture"
ipc.mkdir(parents=True)
wayland = socket.socket(socket.AF_UNIX)
wayland.bind(str(runtime / "wayland-1"))
hyprland = socket.socket(socket.AF_UNIX)
hyprland.bind(str(ipc / ".socket.sock"))
signal.pause()
""")
        self.fake(self.programs / "hyprctl", """#!/bin/sh
if [ "$1" = -j ]; then
    printf '%s\n' '[{"name":"FIXTURE","width":1920,"height":1080}]'
fi
""")
        self.fake(self.programs / "grim", """#!/bin/bash
set -eu
test "$1 $2" = "-o FIXTURE"
test -S "$WAYLAND_DISPLAY"
test "$WAYLAND_DISPLAY" = "$XDG_RUNTIME_DIR/wayland-1"
test -z "${WAYLAND_SOCKET:-}"
touch -- "$3"
""")
        self.env["WAYLAND_SOCKET"] = "999"
        self.env["HYPRLAND_BIN"] = str(self.programs / "Hyprland")
        self.env["HYPRCTL_BIN"] = str(self.programs / "hyprctl")
        self.env["PLAINROOT_HEADLESS_RUNTIME_BASE"] = str(self.root)
        command = ["just", "headless-session", "--existing-only", "--daemons", "none",
                   "--hardware-vulkan", "--", "/usr/bin/sleep", "30"]
        with (self.root / "headless.log").open("w+") as log:
            with subprocess.Popen(command, cwd=WORKSPACE, env=self.env, stdout=log,
                                  stderr=subprocess.STDOUT, start_new_session=True) as session:
                try:
                    for _ in range(80):
                        runs = self.runs()
                        if runs and runs[0]["status"] == "ready":
                            break
                        if session.poll() is not None:
                            log.seek(0)
                            self.fail(log.read())
                        time.sleep(0.05)
                    else:
                        log.seek(0)
                        self.fail(log.read())
                    run_id = runs[0]["run_id"]
                    implicit = self.just("debug-screenshot", "FIXTURE", check=False)
                    self.assertNotEqual(implicit.returncode, 0)
                    capture = self.just("debug-screenshot", "--session", run_id, "FIXTURE")
                    self.assertTrue(Path(capture.stdout.strip()).is_file())
                    stop = self.just("session-stop", run_id, check=False)
                    self.assertEqual(stop.returncode, 0, stop.stderr)
                    session.wait(timeout=8)
                    self.assertEqual(self.runs()[0]["status"], "stopped")
                    stopped = self.just("debug-screenshot", "--session", run_id, "FIXTURE", check=False)
                    self.assertNotEqual(stopped.returncode, 0)
                finally:
                    if session.poll() is None:
                        os.killpg(session.pid, 15)


if __name__ == "__main__":
    unittest.main()
