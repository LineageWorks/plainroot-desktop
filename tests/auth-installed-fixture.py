"""Exercise the installed CLI with a fake provider on a private Secret Service."""
import json
import os
import sys
import tempfile

from keyring_fixture import Keyring

from gi.repository import Gio, GLib


def cli(binary, provider, *arguments, scenario="accepted"):
    flags = Gio.SubprocessFlags.STDOUT_PIPE | Gio.SubprocessFlags.STDERR_PIPE
    runner = Gio.SubprocessLauncher.new(flags)
    runner.setenv("PLAINROOT_LOCALE", "en", True)
    runner.setenv("LD_PRELOAD", provider, True)
    runner.setenv("PLAINROOT_AUTH_DEVICE_SCENARIO", scenario, True)
    process = runner.spawnv([binary, "--json", *arguments])
    loop = GLib.MainLoop()
    output = []

    def done(child, operation):
        _ok, stdout, stderr = child.communicate_utf8_finish(operation)
        status = child.get_exit_status() if child.get_if_exited() else None
        output.extend((status, stdout, stderr))
        loop.quit()

    def timeout():
        process.force_exit()
        return GLib.SOURCE_REMOVE

    timer = GLib.timeout_add_seconds(8, timeout)
    try:
        process.communicate_utf8_async(None, None, done)
        loop.run()
    finally:
        if GLib.MainContext.default().find_source_by_id(timer) is not None:
            GLib.source_remove(timer)
    return output


def verify(binary, provider):
    with tempfile.TemporaryDirectory(prefix="plainroot-auth-cli-") as runtime:
        os.environ["XDG_RUNTIME_DIR"] = runtime
        os.environ["XDG_STATE_HOME"] = os.path.join(runtime, "state")
        keyring = Keyring()
        keyring.has_default = False
        keyring.confirm_mutation = "create"

        def call(*args, **kwargs):
            return cli(binary, provider, "auth", "github", *args, **kwargs)

        status, stdout, stderr = call("sign-in", "fixture", "fixture-app")
        assert status == 0 and json.loads(stdout)["login"] == "github-fixture"
        assert "https://github.com/login/device" in stderr and "ABCD-1234" in stderr
        assert keyring.has_default and keyring.prompt_calls == 2
        assert len(keyring.items) == 1
        keyring.confirm_mutation = None
        item = next(iter(keyring.items.values()))
        assert item["value"].endswith(b"\n0\nrefresh-zero")
        before_refresh = item["value"]

        status, stdout, _ = call("status", "fixture", "--oauth", scenario="no-refresh")
        view = json.loads(stdout)
        assert status == 0 and view["verified_account_id"] == 12345
        assert view["refresh_expires_unix_seconds"] > 0 and view["method"] == "oauth-device"
        assert item["value"].endswith(b"\n0\nrefresh-zero")
        assert "refresh-zero" not in stdout and keyring.prompt_calls == 2

        status, _, stderr = call("sign-in", "fixture", "fixture-app", scenario="wrong-account")
        error = json.loads(stderr.splitlines()[-1])
        assert status == 4 and error["error"]["code"] == "github_account_mismatch"
        assert item["value"].endswith(b"\n0\nrefresh-zero")

        status, stdout, _ = call("repos", "fixture", "--oauth")
        assert status == 0 and json.loads(stdout)["repositories"] == []
        assert item["value"].endswith(b"\n0\nrefresh-next")

        # A backend can acknowledge the write and then roll back before syncing it.
        item["value"] = before_refresh
        status, _, stderr = call("repos", "fixture", "--oauth")
        assert status == 4 and json.loads(stderr)["error"]["code"] == "github_sign_in_required"
        assert item["value"] == before_refresh
        status, stdout, _ = call("sign-in", "fixture", "fixture-app")
        assert status == 0 and json.loads(stdout)["login"] == "github-fixture"
        status, stdout, _ = call("repos", "fixture", "--oauth")
        assert status == 0 and json.loads(stdout)["repositories"] == []
        assert item["value"].endswith(b"\n0\nrefresh-next")

        keyring.confirm_mutation = "delete"
        keyring.dismiss_confirmation = True
        status, _, stderr = call("remove", "fixture", "--oauth", "--yes")
        assert status == 4 and json.loads(stderr)["error"]["code"] == "operation_cancelled"
        assert len(keyring.items) == 1 and keyring.prompt_calls == 3

        keyring.dismiss_confirmation = False
        status, stdout, _ = call("remove", "fixture", "--oauth", "--yes")
        assert status == 0 and json.loads(stdout)["removed"] is True and not keyring.items
        assert keyring.prompt_calls == 4

        status, _, stderr = call("status", "fixture", "--oauth", scenario="no-refresh")
        assert status == 4 and json.loads(stderr)["error"]["code"] == "credential_missing"
        print("Installed CLI verified enrollment, profile status, account binding, refresh after restart, and removal.")


if __name__ == "__main__":
    verify(*sys.argv[1:])
