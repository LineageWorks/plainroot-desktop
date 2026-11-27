#!/usr/bin/env python3
"""Read and update the versioned records of local Plainroot sessions."""

import argparse
import fcntl
import json
import os
from pathlib import Path
import re
import select
import shutil
import signal
import stat
import subprocess
import sys
import tempfile
import time
from contextlib import ExitStack, contextmanager

DAEMONS = "settingsd notificationsd storaged networkd wallpaperd pluginsd filechooser".split()


def registry():
    return Path(os.environ.get("PLAINROOT_SESSION_REGISTRY",
                              Path.home() / "plainroot-debug-data" / "sessions")).absolute()


def names(selection):
    if selection == "all":
        return DAEMONS
    return [] if selection in ("", "none") else selection.split(",")


def process_stat(pid):
    try:
        fields = Path(f"/proc/{pid}/stat").read_text(errors="replace").rsplit(") ", 1)[1].split()
        if fields[0] != "Z":
            return int(fields[1]), fields[19]
    except (FileNotFoundError, PermissionError, ProcessLookupError):
        pass
    return None


def read_result(directory):
    result = json.loads((directory / "run.json").read_text())
    if result["schema_version"] != 1:
        raise ValueError("unsupported session result schema")
    return result


@contextmanager
def update_result(directory):
    with (directory / ".result.lock").open("a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        result = read_result(directory) if (directory / "run.json").is_file() else {}
        yield result
        with tempfile.NamedTemporaryFile(mode="w", encoding="utf-8", dir=directory,
                                         prefix=".result-", delete=False) as stream:
            try:
                json.dump(result, stream, indent=2, ensure_ascii=True)
                stream.write("\n")
                stream.close()
                os.replace(stream.name, directory / "run.json")
            finally:
                Path(stream.name).unlink(missing_ok=True)


def start(kind, destination, pid, build_root, stage_prefix, selection, required):
    root = registry()
    root.mkdir(mode=0o700, parents=True, exist_ok=True)
    if root.is_symlink() or root.stat().st_uid != os.getuid() or root.stat().st_mode & 0o022:
        raise ValueError(f"session registry must be owned by this user and protected: {root}")
    entry = Path(tempfile.mkdtemp(prefix=f"{kind}-", dir=root))
    run_id = entry.name
    directory = entry.resolve()
    if destination:
        directory = Path(destination).resolve()
    try:
        with update_result(directory) as result:
            result.update(schema_version=1, run_id=run_id, kind=kind, status="starting",
                          artifact_dir=str(directory), workspace=str(Path(__file__).resolve().parents[1]),
                          build_root=build_root or None, staged_prefix=stage_prefix or None,
                          exit_code=None, launcher_pid=int(pid),
                          launcher_start=process_stat(pid)[1],
                          required_daemons=names(required),
                          daemons={key: {"status": "pending" if key in names(selection) else "disabled"}
                                   for key in DAEMONS})
        if destination:
            entry.rmdir()
            entry.symlink_to(directory, target_is_directory=True)
    except BaseException:
        if entry.is_dir() and not entry.is_symlink() and not any(entry.iterdir()):
            entry.rmdir()
        raise
    print(directory)


def internal_update(action, directory, args):
    with update_result(Path(directory)) as result:
        if result["exit_code"] is not None:
            return
        if action == "daemon":
            key, status, log, reason = args
            result["daemons"][key] = {"status": status, "log": log or None,
                                      "reason": reason or None}
        elif action == "ready":
            runtime, display = args
            if runtime and display:
                actual = (Path(runtime).resolve() / display)
                info = actual.lstat()
                if (actual.parent != Path(runtime).resolve() or not stat.S_ISSOCK(info.st_mode)
                        or info.st_uid != os.getuid()):
                    raise ValueError("session did not report an owned Wayland socket")
                result["wayland_socket"] = str(actual)
                result["wayland_socket_identity"] = [info.st_dev, info.st_ino]
            result["status"] = "ready"
        else:
            status = int(args[0])
            result["exit_code"] = status
            result["status"] = "stopped" if status in (0, 130, 143) else "failed"
            for daemon in result["daemons"].values():
                if daemon["status"] == "pending":
                    daemon.update(status="not_started", reason="session ended before startup")


def show_plan(args):
    machine, kind, build_root, build_action, missing, prefix, stage, repositories, selection, required, program, compositor, *details = args
    plan = {
        "schema_version": 1, "kind": kind, "build_root": build_root,
        "build_action": build_action, "first_unconfigured_project": missing or None,
        "staged_prefix": prefix or None, "stage_action": stage,
        "repositories": repositories, "selected_daemons": names(selection),
        "required_daemons": names(required), "program": program or None,
        "program_present": (os.path.isfile(program) and os.access(program, os.X_OK)) if program else None,
        "compositor": compositor or None, "runtime_verified": False,
    }
    plan.update((key, value or None) for key, value in zip(details[::2], details[1::2]))
    if "monitor_count" in plan:
        plan["monitor_count"] = int(plan["monitor_count"])
    if "software_vulkan" in plan:
        plan["software_vulkan"] = plan["software_vulkan"] == "1"
    print_report(plan, machine == "1")


def print_report(report, machine):
    if machine:
        print(json.dumps(report, indent=2))
    else:
        for key, value in report.items():
            print(f"{key}: {json.dumps(value, ensure_ascii=False)}")


def doctor(machine, build_root, missing_project, staged_prefix):
    programs = ("just", "meson", "ninja", "python3", "dbus-run-session", "gdbus",
                os.environ.get("HYPRLAND_BIN", "Hyprland"), os.environ.get("HYPRCTL_BIN", "hyprctl"),
                "wezterm", "grim", "wf-recorder")
    runtime = os.environ.get("XDG_RUNTIME_DIR")
    display = os.environ.get("WAYLAND_DISPLAY")
    socket = Path(runtime) / display if runtime and display else None
    icd = Path(os.environ.get("PLAINROOT_HEADLESS_VULKAN_ICD",
                              "/usr/share/vulkan/icd.d/lvp_icd.x86_64.json"))
    checks = {
        "schema_version": 1, "tools": {program: shutil.which(program) for program in programs},
        "build_root": build_root, "build_configured": not missing_project,
        "first_unconfigured_project": missing_project or None, "staged_prefix": staged_prefix,
        "stage_present": Path(staged_prefix).is_dir(),
        "host_wayland_socket_present": socket.is_socket() if socket else False,
        "host_hyprland_instance_present": bool(os.environ.get("HYPRLAND_INSTANCE_SIGNATURE")),
        "headless_software_icd": str(icd), "headless_software_icd_readable": os.access(icd, os.R_OK),
        "headless_support": "unknown",
    }
    print_report(checks, machine == "--json")


def get_run(run_id):
    if not re.fullmatch(r"(nested|headless|staged)-[a-z0-9_]+", run_id):
        raise ValueError(f"invalid session ID: {run_id}")
    directory = (registry() / run_id).resolve(strict=True)
    for path in (registry(), directory, directory / "run.json"):
        if path.stat().st_uid != os.getuid() or path.stat().st_mode & 0o022:
            raise ValueError(f"session record must be owned by this user and protected: {path}")
    result = read_result(directory)
    if result["run_id"] != run_id or Path(result["artifact_dir"]) != directory:
        raise ValueError(f"session record does not match {run_id}")
    if result["status"] in ("starting", "ready") and not live_launcher(result):
        result["status"] = "lost"
    return result


def live_launcher(result):
    identity = process_stat(result["launcher_pid"])
    return identity is not None and identity[1] == result["launcher_start"]


def session_stop(result):
    if result["status"] in ("stopped", "failed"):
        print(f'{result["run_id"]} has already exited.')
        return
    if not live_launcher(result):
        raise ValueError("session launcher is no longer running")
    launcher = result["launcher_pid"]
    expected_script = {
        "nested": "debug-session.sh",
        "headless": "headless-session.sh",
        "staged": "run-staged-session-launcher.sh",
    }[result["kind"]]
    command = Path(f"/proc/{launcher}/cmdline").read_bytes().split(b"\0")
    if len(command) < 2 or Path(os.fsdecode(command[1])).name != expected_script:
        raise ValueError("session launcher no longer matches its recorded script")
    caller = os.getpid()
    while caller > 1:
        if caller == launcher:
            raise ValueError("stop this session from another terminal")
        identity = process_stat(caller)
        if identity is None:
            break
        caller = identity[0]

    # /proc/PID/task/PID/children requires a kernel option. Build the tree
    # from proc stat so it also works on kernels without that file.
    children = {}
    for entry in Path("/proc").iterdir():
        if entry.name.isdecimal() and (identity := process_stat(entry.name)):
            children.setdefault(identity[0], []).append((int(entry.name), identity))

    def capture_tree(pid, identity, stack):
        if process_stat(pid) != identity:
            return []
        try:
            fd = os.pidfd_open(pid)
        except ProcessLookupError:
            return []
        stack.callback(os.close, fd)
        if process_stat(pid) != identity:
            return []
        handles = []
        for child, child_identity in children.get(pid, ()):
            handles.extend(capture_tree(child, child_identity, stack))
        return handles + [fd]

    root_identity = process_stat(launcher)
    if root_identity is None or root_identity[1] != result["launcher_start"]:
        raise ValueError("session launcher exited before it could be stopped")
    with ExitStack() as stack:
        handles = capture_tree(launcher, root_identity, stack)
        if not handles:
            raise ValueError("session launcher exited before it could be stopped")
        pending = set(handles)
        poller = select.poll()
        for fd in handles:
            poller.register(fd, select.POLLIN)
            try:
                signal.pidfd_send_signal(fd, signal.SIGTERM)
            except ProcessLookupError:
                pass
        deadline = time.monotonic() + 5
        while pending:
            timeout = int((deadline - time.monotonic()) * 1000)
            if timeout <= 0:
                raise ValueError("session did not stop within 5 seconds")
            for fd, _ in poller.poll(timeout):
                pending.remove(fd)
                poller.unregister(fd)
    print(f'Stopped {result["run_id"]}.')


def capture(args):
    result = get_run(args.session)
    if result["status"] != "ready" or result["kind"] == "staged":
        raise ValueError("capture requires a ready nested or headless session")
    if not re.fullmatch(r"[A-Za-z0-9_.:-]+", args.monitor):
        raise ValueError("invalid Wayland output name")
    delay = getattr(args, "delay", "0")
    if not re.fullmatch(r"[0-9]{1,9}(\.[0-9]{1,3})?", delay):
        raise ValueError("delay must be seconds, optionally with up to three decimal places")
    time.sleep(float(delay))
    socket = Path(result["wayland_socket"])
    info = socket.lstat()
    if (not live_launcher(result) or not stat.S_ISSOCK(info.st_mode)
            or info.st_uid != os.getuid()
            or [info.st_dev, info.st_ino] != result["wayland_socket_identity"]):
        raise ValueError("session Wayland socket is no longer available")
    env = dict(os.environ, XDG_RUNTIME_DIR=str(socket.parent), WAYLAND_DISPLAY=str(socket))
    env.pop("WAYLAND_SOCKET", None)
    suffix = ".png" if args.command == "screenshot" else ".mp4"
    destination = Path(result["artifact_dir"]) / "captures"
    destination.mkdir(mode=0o700, exist_ok=True)
    path = destination / f"{args.command}-{args.monitor}-{time.time_ns()}{suffix}"
    tool = ["grim", "-o", args.monitor] if suffix == ".png" else ["wf-recorder", "-o", args.monitor, "-f"]
    print(path, flush=True)
    os.execvpe(tool[0], [*tool, str(path)], env)


def public_command(argv):
    parser = argparse.ArgumentParser(description="Inspect or manage an identified Plainroot session")
    subparsers = parser.add_subparsers(dest="command", required=True)
    for command in ("status", "logs", "stop", "screenshot", "record"):
        options = subparsers.add_parser(command)
        if command in ("status", "logs"):
            options.add_argument("--json", action="store_true")
            options.add_argument("run_id", nargs="?")
        elif command == "stop":
            options.add_argument("run_id")
        else:
            options.add_argument("--session", default=os.environ.get("PLAINROOT_SESSION_RUN_ID"))
            options.add_argument("monitor")
            if command == "screenshot":
                options.add_argument("delay", nargs="?", default="0")
    args = parser.parse_args(argv)
    run_id = getattr(args, "run_id", None) or getattr(args, "session", None)
    if args.command in ("screenshot", "record"):
        if not run_id:
            parser.error("pass --session RUN_ID or capture from inside a debug session")
        capture(args)
        return
    if run_id:
        result = get_run(run_id)
        if args.command == "stop":
            session_stop(result)
            return
        results = [result]
    elif args.command == "status":
        results = [get_run(path.name) for path in sorted(registry().glob("*")) if (path / "run.json").is_file()]
    else:
        parser.error("pass a session ID")
    if args.command == "logs":
        directory = Path(results[0]["artifact_dir"])
        logs = [str(path) for path in sorted(directory.glob("*.log"))]
        print(json.dumps(logs, indent=2) if args.json else "\n".join(logs))
    elif args.json:
        print(json.dumps(results[0] if run_id else results, indent=2))
    else:
        for result in results:
            print(result["run_id"], result["status"], result["artifact_dir"])


def main(action, *args):
    if action == "start":
        start(*args)
    elif action in ("daemon", "ready", "finish"):
        internal_update(action, args[0], args[1:])
    elif action == "plan":
        show_plan(args)
    elif action == "doctor":
        doctor(*args)
    else:
        public_command([action, *args])


if __name__ == "__main__":
    try:
        main(*sys.argv[1:])
    except (OSError, ValueError) as error:
        print(f"error: {error}", file=sys.stderr)
        sys.exit(1)
