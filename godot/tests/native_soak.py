"""Run the native Godot soak against a release payload or the local project.

macOS: python3 native_soak.py --godot /path/to/Godot.app/Contents/MacOS/Godot --pack /path/to/game.app/Contents/Resources/game.pck
Windows: py -3 native_soak.py --godot C:/Godot/Godot_v4.7.2-stable_win64.exe --pack C:/Games/WildernessHunt.exe

Use the matching official editor executable, and extract the Windows zip first.
Pass --source instead of --pack to test the repo after an editor import.
Pass --probe for a short headless resource and isolation check. Pass --background
for a fixed-step walkthrough of all four maps and disk-backed camp reloads. The native soak
opens a window and typically needs 45–60 minutes. Each invocation creates a fresh
report directory and retains its logs, events, memory samples, and test saves.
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
    mode.add_argument("--background", action="store_true", help="Play all four maps headlessly at fixed simulation steps")
    parser.add_argument("--output", type=Path, help="Parent for a new isolated report directory (defaults to the OS temp directory)")
    parser.add_argument("--timeout-minutes", type=int, default=90, help="Native process deadline (default 90 minutes)")
    config = parser.parse_args()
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
    if config.probe or config.background:
        command.extend(["--headless", "--audio-driver", "Dummy"])
    command.extend(["--main-pack", str(pack)] if pack else ["--path", str(scripts.parent)])
    command.extend([
        "--script", str(scripts / ("background_campaign.gd" if config.background else "native_soak.gd")), "--log-file", str(scratch / "engine.log"),
        "--", str(scratch), str(scripts / "hunt_test_policy.gd"),
    ])
    if config.probe:
        command.append("--probe")
    deadline = 60 if config.probe else config.timeout_minutes * 60
    manifest = {
        "command": command, "pack_sha256": sha256(pack) if pack else None,
        "timeout_seconds": deadline, "probe": config.probe, "background": config.background,
    }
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
    if not config.probe and not config.background:
        passed = passed and len(steady_rss) >= 2
    result = 124 if timed_out else 130 if interrupted else 0 if passed and child.returncode == 0 else 1
    summary = {
        "exit_code": result, "engine_exit_code": child.returncode, "elapsed_s": round(time.monotonic() - started, 2),
        "timed_out": timed_out, "interrupted": interrupted, "last_event": last_event,
        "report_error": report_error, "script_errors": script_errors,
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
