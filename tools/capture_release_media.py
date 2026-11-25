"""Capture Mac release screenshots and a gameplay clip from a numbered export."""

import argparse
import json
import os
from pathlib import Path
import re
import shutil
import struct
import subprocess
import sys
from tempfile import TemporaryDirectory

from verify_desktop_launch import release_member, sha256, verify_hash


TESTS = Path(__file__).resolve().parents[1] / "godot" / "tests"
SIZE = (1920, 1080)
VIDEO_FPS = 30


def run(command, folder, timeout):
    result = subprocess.run(command, cwd=folder, capture_output=True, text=True, errors="replace", timeout=timeout)
    logs = result.stdout + result.stderr
    if result.returncode or "SCRIPT ERROR:" in logs:
        raise RuntimeError(f"{Path(command[0]).name} failed.\n{logs[-4000:]}")
    return logs


def capture_scene(engine, pack, scratch, folder, mode, version):
    folder.mkdir()
    command = [
        str(engine), "--main-pack", str(pack), "--script", str(scratch / "release_media.gd"),
        "--audio-driver", "Dummy", "--log-file", str(scratch / f"{mode}-engine.log"),
        "--windowed", "--resolution", f"{SIZE[0]}x{SIZE[1]}",
    ]
    if mode == "check":
        command.append("--headless")
    elif mode == "video":
        command.extend(["--write-movie", str(scratch / "gameplay.avi"), "--fixed-fps", str(VIDEO_FPS), "--disable-vsync"])
    command.extend(["--", str(folder), str(scratch / "hunt_test_policy.gd"), mode])
    logs = run(command, scratch, 180)
    marker = folder / "capture.json"
    if not marker.is_file():
        raise RuntimeError(f"Godot exited without completing {mode}.\n{logs[-4000:]}")
    report = json.loads(marker.read_text(encoding="utf-8"))
    if report["version"] != version:
        raise RuntimeError("The captured game version does not match the candidate.")
    return report


def screenshot_records(folder, names):
    if not names or len(names) != len(set(names)):
        raise RuntimeError("Expected unique screenshots from the release capture.")
    records = []
    for name in names:
        screenshot = release_member(folder, name)
        with screenshot.open("rb") as stream:
            header = stream.read(24)
            stream.seek(-12, os.SEEK_END)
            footer = stream.read()
        if (screenshot.suffix != ".png" or header[:16] != b"\x89PNG\r\n\x1a\n\x00\x00\x00\x0dIHDR"
                or footer != b"\x00\x00\x00\x00IEND\xaeB\x60\x82"):
            raise RuntimeError(f"Invalid screenshot {name}.")
        if struct.unpack(">II", header[16:]) != SIZE:
            raise RuntimeError(f"Screenshot {name} does not have the requested dimensions.")
        records.append({"file": name, "sha256": sha256(screenshot)})
    return records


def video_record(clip, plan):
    details = run(["/usr/bin/avmediainfo", str(clip), "--brief"], clip.parent, 30)
    video = re.search(
        r"^Track \d+: Video, Enabled, Format: H\.264, Dimensions: (\d+) x (\d+), ([\d.]+) fps, [^,]+, ([\d.]+) seconds",
        details, re.MULTILINE,
    )
    audio = re.search(r"^Track \d+: Sound, Enabled, Format: MPEG-4 AAC,", details, re.MULTILINE)
    if video is None or audio is None:
        raise RuntimeError(f"Expected a playable H.264 clip with game audio.\n{details[-4000:]}")
    width, height, fps, duration = video.groups()
    expected_duration = plan["planned_frames"] / VIDEO_FPS
    if (int(width), int(height)) != SIZE or abs(float(fps) - VIDEO_FPS) > 0.1 or abs(float(duration) - expected_duration) > 1.5:
        raise RuntimeError(f"The clip has unexpected dimensions, frame rate, or duration.\n{details[-4000:]}")
    return {"file": clip.name, "sha256": sha256(clip), "fps": float(fps), "duration_seconds": float(duration), "audio_track": True}


def create_media(engine, manifest_path, destination, check):
    manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    version = manifest["version"]
    fields = manifest["macos"]
    bundle = release_member(manifest_path.parent, fields["app"])
    pack, = (bundle / "Contents" / "Resources").glob("*.pck")
    if str(pack.relative_to(bundle)) != fields["pack"]:
        raise RuntimeError("The bundle payload path does not match the candidate.")
    engine_version = subprocess.check_output([str(engine), "--version"], text=True, timeout=15).strip()
    if engine_version != manifest["engine"]:
        raise RuntimeError("The Godot executable must match the version in the candidate manifest.")
    if os.path.lexists(destination):
        raise RuntimeError(f"Capture destination already exists: {destination}")
    destination.parent.mkdir(parents=True, exist_ok=True)
    with TemporaryDirectory(prefix=".wilderness-capture-", dir=destination.parent) as directory:
        scratch = Path(directory)
        frozen_pack = scratch / pack.name
        shutil.copyfile(pack, frozen_pack)
        verify_hash(frozen_pack, fields["pack_sha256"])
        for name in ("release_media.gd", "hunt_test_policy.gd"):
            shutil.copyfile(TESTS / name, scratch / name)
        scenes = scratch / "scenes"
        report = capture_scene(engine, frozen_pack, scratch, scenes, "check" if check else "screenshots", version)
        media = scratch / "media"
        media.mkdir()
        index = {
            "version": version, "source_commit": manifest["source_commit"], "engine": engine_version,
            "pack_sha256": fields["pack_sha256"], "mode": "check" if check else "rendered",
            "driver_sha256": sha256(scratch / "release_media.gd"), "policy_sha256": sha256(scratch / "hunt_test_policy.gd"),
            "width": SIZE[0], "height": SIZE[1], "scenes": report,
        }
        if not check:
            index["screenshots"] = screenshot_records(scenes, report["screenshots"])
            for still in index["screenshots"]:
                name = still["file"]
                (scenes / name).rename(media / name)
            recording = capture_scene(engine, frozen_pack, scratch, scratch / "recording", "video", version)
            clip = media / "gameplay.mp4"
            run(["/usr/bin/avconvert", "--source", str(scratch / "gameplay.avi"), "--preset", "Preset1920x1080", "--output", str(clip)], scratch, 180)
            index["video"] = {**video_record(clip, recording["video"]), "scenes": recording}
        (media / "capture-manifest.json").write_text(json.dumps(index, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
        if os.path.lexists(destination):
            raise RuntimeError(f"Capture destination already exists: {destination}")
        media.rename(destination)
    return destination / "capture-manifest.json"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", required=True, type=Path, help="Exact candidate's Godot editor executable")
    parser.add_argument("--manifest", required=True, type=Path, help="Manifest next to the candidate's Mac application")
    parser.add_argument("--output", required=True, type=Path, help="New folder for the capture files")
    parser.add_argument("--check", action="store_true", help="Exercise the scenes headlessly without generating media")
    args = parser.parse_args()
    if sys.platform != "darwin":
        parser.error("This capture command uses the Mac payload and macOS video encoder.")
    try:
        output = args.output.expanduser().absolute()
        print(create_media(args.godot.expanduser().resolve(), args.manifest.expanduser().resolve(), output, args.check))
    except (OSError, RuntimeError, ValueError, KeyError, TypeError, struct.error, subprocess.SubprocessError) as error:
        parser.exit(1, f"Release capture failed: {error}\n")


if __name__ == "__main__":
    main()
