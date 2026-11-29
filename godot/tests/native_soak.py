"""Run the native Godot soak against a release payload or the local project.

macOS: python3 native_soak.py --godot /path/to/Godot.app/Contents/MacOS/Godot --pack /path/to/game.app/Contents/Resources/game.pck
Windows: py -3 native_soak.py --godot C:/Godot/Godot_v4.7.2-stable_win64.exe --pack C:/Games/WildernessHunt.exe

Use the matching official editor executable, and extract the Windows zip first.
Pass --source instead of --pack to test the repo after an editor import.
The default run walks all four maps at fixed steps without opening a window.
Pass --probe for a short headless resource and isolation check. Pass --realtime
to run three hunts at normal speed without a window, or --window to include a
native window and rendering. Pass --offscreen on macOS to render into a GPU
viewport without presenting frames to the desktop. Real-time modes typically
need 45–60 minutes.
Each invocation creates a fresh report directory with logs, events, memory samples,
and test saves.
"""

import argparse
import hashlib
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import time


def file_path(parser, value):
    path = Path(value).expanduser().resolve()
    if not path.is_file():
        parser.error(f"File does not exist: {path}")
    return path


def sha256(path):
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for block in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(block)
    return digest.hexdigest()


def rss_kib(pid):
    if sys.platform == "win32":
        args = [
            "powershell.exe", "-NoProfile", "-NonInteractive", "-Command",
            f"(Get-Process -Id {pid} -ErrorAction Stop).WorkingSet64",
        ]
        unit = 1024
    else:
        args = ["/bin/ps", "-o", "rss=", "-p", str(pid)]
        unit = 1
    try:
        output = subprocess.check_output(args, stderr=subprocess.DEVNULL, timeout=5)
        return int(output.strip()) // unit
    except (OSError, subprocess.SubprocessError, ValueError):
        return None


def stop(child):
    if child.poll() is not None:
        return
    child.terminate()
    try:
        child.wait(timeout=10)
    except subprocess.TimeoutExpired:
        child.kill()
        child.wait()


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--godot", required=True, help="Matching official Godot editor executable")
    target = parser.add_mutually_exclusive_group(required=True)
    target.add_argument("--pack", help="Exact release .pck or Windows .exe with an embedded PCK")
    target.add_argument("--source", action="store_true", help="Run against the imported Godot project in this repo")
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--probe", action="store_true", help="Check the selected resources headlessly, without playing")
    mode.add_argument("--background", action="store_true", help="Play all four maps headlessly at fixed simulation steps (default)")
    mode.add_argument("--realtime", action="store_true", help="Play three hunts using the real engine clock without a window")
    mode.add_argument("--window", action="store_true", help="Open the game window for the real-time native soak")
    mode.add_argument("--offscreen", action="store_true", help="Use a Mac GPU viewport for three real-time hunts")
    parser.add_argument("--all-difficulties", action="store_true", help="Extend the background run through all difficulty unlocks")
    parser.add_argument("--macos-arch", choices=("arm64", "x86_64"), help="Run Godot using a specific macOS architecture")
    parser.add_argument("--output", type=Path, help="Parent for a new isolated report directory (defaults to the OS temp directory)")
    parser.add_argument("--timeout-minutes", type=int, default=90, help="Native process deadline (default 90 minutes)")
    config = parser.parse_args()
    native = config.window or config.offscreen
    background = not (config.probe or native or config.realtime)
    if config.macos_arch and sys.platform != "darwin":
        parser.error("--macos-arch requires macOS.")
    if config.offscreen and sys.platform != "darwin":
        parser.error("--offscreen requires macOS.")
    if config.all_difficulties and not background:
        parser.error("--all-difficulties requires a background campaign")
    if config.timeout_minutes < 1:
        parser.error("The timeout must be at least one minute.")
    engine = file_path(parser, config.godot)
    pack = file_path(parser, config.pack) if config.pack else None

    scripts = Path(__file__).resolve().parent
    output = config.output.expanduser().resolve() if config.output else None
    if output:
        output.mkdir(parents=True, exist_ok=True)
    scratch = Path(tempfile.mkdtemp(prefix="wilderness-soak-", dir=output)).resolve()
    command = [str(engine)]
    if config.macos_arch:
        command = ["/usr/bin/arch", f"-{config.macos_arch}", *command]
    engine_prefix_length = len(command)
    if not native:
        command.extend(["--headless", "--audio-driver", "Dummy"])
    elif config.offscreen:
        command.extend(["--windowed", "--resolution", "300x115", "--audio-driver", "Dummy"])
    project_arg_index = len(command)
    command.extend(["--main-pack", str(pack)] if pack else ["--path", str(scripts.parent)])
    command.extend([
        "--script", str(scripts / ("background_campaign.gd" if background else "native_soak.gd")), "--log-file", str(scratch / "engine.log"),
        "--", str(scratch), str(scripts / "hunt_test_policy.gd"),
    ])
    if config.probe:
        command.append("--probe")
    if config.realtime:
        command.append("--realtime")
    if config.offscreen:
        command.append("--offscreen")
    if config.all_difficulties:
        command.append("--all-difficulties")
    deadline = 60 if config.probe else config.timeout_minutes * 60
    manifest = {
        "command": command,
        "pack_sha256": sha256(pack) if pack else None,
        "timeout_seconds": deadline,
        "probe": config.probe,
        "background": background,
        "all_difficulties": config.all_difficulties,
        "window": config.window,
        "offscreen_gpu": config.offscreen,
        "realtime_headless": config.realtime,
    }
    if config.macos_arch:
        manifest["macos_arch"] = config.macos_arch
    (scratch / "manifest.json").write_text(json.dumps(manifest, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    print(f"Report directory: {scratch}", flush=True)
    started = time.monotonic()
    timed_out = False
    interrupted = False
    steady_rss = []
    with (scratch / "native.out").open("w", encoding="utf-8") as console, (scratch / "rss.jsonl").open("w", encoding="utf-8") as memory:
        child = subprocess.Popen(command, cwd=scratch, stdout=console, stderr=subprocess.STDOUT)
        (scratch / "pid").write_text(f"{child.pid}\n", encoding="utf-8")
        try:
            while child.poll() is None:
                elapsed = time.monotonic() - started
                if elapsed >= deadline:
                    timed_out = True
                    stop(child)
                    break
                if not config.probe:
                    rss = rss_kib(child.pid)
                    if rss is not None:
                        memory.write(json.dumps({"elapsed_s": round(elapsed, 2), "rss_kib": rss}) + "\n")
                        memory.flush()
                        if elapsed >= 60:
                            steady_rss.append(rss)
                try:
                    child.wait(timeout=max(0.01, min(30, deadline - (time.monotonic() - started))))
                except subprocess.TimeoutExpired:
                    pass
        except KeyboardInterrupt:
            interrupted = True
            stop(child)

    expected_event = "probe" if config.probe else "terminal"
    events_path = scratch / "events.jsonl"
    last_event = None
    report_error = None
    if events_path.exists():
        try:
            with events_path.open(encoding="utf-8") as events:
                for line in events:
                    last_event = json.loads(line)
        except (OSError, ValueError) as error:
            report_error = str(error)
    engine_log = scratch / "engine.log"
    script_errors = []
    if engine_log.exists():
        script_errors = [line for line in engine_log.read_text(encoding="utf-8", errors="replace").splitlines() if line.startswith("SCRIPT ERROR:")]
    passed = (
        isinstance(last_event, dict) and last_event.get("event") == expected_event
        and last_event.get("ok" if config.probe else "passed") and not script_errors and report_error is None
    )
    if native or config.realtime:
        passed = passed and len(steady_rss) >= 2
    restart = None
    if not config.probe and passed and child.returncode == 0:
        restart_path = scratch / "profile-restart.json"
        restart_log = scratch / "restart-engine.log"
        restart_command = [
            *command[:engine_prefix_length], "--headless", "--audio-driver", "Dummy",
            *command[project_arg_index:], "--verify-restart",
        ]
        if config.realtime:
            restart_command.remove("--realtime")
        if config.offscreen:
            restart_command.remove("--offscreen")
        restart_command[restart_command.index("--log-file") + 1] = str(restart_log)
        with (scratch / "restart.out").open("w", encoding="utf-8") as console:
            try:
                reopened = subprocess.run(restart_command, cwd=scratch, stdout=console, stderr=subprocess.STDOUT, timeout=20)
                restart = json.loads(restart_path.read_text(encoding="utf-8")) if restart_path.is_file() else None
                restart_errors = restart_log.read_text(encoding="utf-8", errors="replace").splitlines()
                script_errors.extend(line for line in restart_errors if line.startswith("SCRIPT ERROR:"))
                passed = reopened.returncode == 0 and isinstance(restart, dict) and restart.get("passed") is True and not script_errors
            except (OSError, ValueError, subprocess.TimeoutExpired) as error:
                report_error = str(error)
                passed = False
    result = 124 if timed_out else 130 if interrupted else 0 if passed and child.returncode == 0 else 1
    summary = {
        "exit_code": result, "engine_exit_code": child.returncode, "elapsed_s": round(time.monotonic() - started, 2),
        "timed_out": timed_out, "interrupted": interrupted, "last_event": last_event,
        "report_error": report_error, "script_errors": script_errors, "profile_restart": restart,
        "rss": {
            "samples_after_first_minute": len(steady_rss),
            "minimum_kib": min(steady_rss, default=None),
            "maximum_kib": max(steady_rss, default=None),
            "last_kib": steady_rss[-1] if steady_rss else None,
        },
    }
    (scratch / "summary.json").write_text(json.dumps(summary, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    print(f"Exit {result} after {summary['elapsed_s']}s. See {scratch / 'summary.json'}", flush=True)
    return result


if __name__ == "__main__":
    raise SystemExit(main())
