"""Capture Mac release screenshots and a gameplay clip from a numbered export."""

import argparse
import json
import mmap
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
SIZE = (1728, 1080)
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


def avi_chunks(data, start, stop):
    offset = start
    while offset < stop:
        if offset + 8 > stop:
            raise RuntimeError("The recorded AVI contains a truncated chunk header.")
        tag, size = struct.unpack_from("<4sI", data, offset)
        content = offset + 8
        end = content + size
        next_offset = end + size % 2
        if next_offset > stop:
            raise RuntimeError("The recorded AVI contains a truncated chunk.")
        yield tag, offset, content, end
        offset = next_offset


def make_avi_compatible(path):
    # Godot 4.7.2 uses a short RIFF length and identifies its MJPEG chunks as uncompressed frames.
    # Apple's decoder needs the full container length and the compressed-frame tag in both tables.
    with path.open("r+b") as stream, mmap.mmap(stream.fileno(), 0) as data:
        riff, size, kind = struct.unpack_from("<4sI4s", data)
        if (riff, kind) != (b"RIFF", b"AVI ") or len(data) - size not in (8, 78):
            raise RuntimeError("Godot did not produce a complete AVI recording.")
        sections = list(avi_chunks(data, 12, len(data)))
        (movie_start, movie_end), = [(start + 4, end) for tag, _, start, end in sections if tag == b"LIST" and data[start:start + 4] == b"movi"]
        (index_start, index_end), = [(start, end) for tag, _, start, end in sections if tag == b"idx1"]
        if (index_end - index_start) % 16:
            raise RuntimeError("The AVI frame index is incomplete.")
        base = movie_start - 4
        frames = {
            offset - base: (offset, end - content)
            for tag, offset, content, end in avi_chunks(data, movie_start, movie_end)
            if tag in (b"00db", b"00dc")
        }
        markers = []
        for offset in range(index_start, index_end, 16):
            tag, _, relative, length = struct.unpack_from("<4sIII", data, offset)
            if tag not in (b"00db", b"00dc"):
                continue
            frame = frames.pop(relative, None)
            if frame is None:
                raise RuntimeError("An AVI index entry points outside the JPEG frame headers.")
            frame_offset, payload_size = frame
            if length not in (payload_size, payload_size + payload_size % 2) or data[frame_offset + 8:frame_offset + 10] != b"\xff\xd8":
                raise RuntimeError("An AVI index entry does not match its JPEG payload.")
            markers.extend((frame_offset, offset))
        if not markers or frames:
            raise RuntimeError("The AVI frame index does not match the JPEG frames.")
        for offset in markers:
            data[offset:offset + 4] = b"00dc"
        struct.pack_into("<I", data, 4, len(data) - 8)
        data.flush()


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
    engine_version = subprocess.check_output([str(engine), "--version"], text=True, timeout=15).strip()
    if engine_version != manifest["engine"]:
        raise RuntimeError("The Godot executable must match the version in the candidate manifest.")
    if os.path.lexists(destination):
        raise RuntimeError(f"Capture destination already exists: {destination}")
    destination.parent.mkdir(parents=True, exist_ok=True)
    with TemporaryDirectory(prefix=".wilderness-capture-", dir=destination.parent) as directory:
        scratch = Path(directory)
        bundle_directory = manifest_path.parent
        if "archive" in fields:
            archive = release_member(bundle_directory, fields["archive"])
            verify_hash(archive, fields["archive_sha256"])
            bundle_directory = scratch / "unpacked"
            bundle_directory.mkdir()
            run(["/usr/bin/ditto", "-x", "-k", str(archive), str(bundle_directory)], scratch, 120)
        bundle = release_member(bundle_directory, fields["app"])
        pack, = (bundle / "Contents" / "Resources").glob("*.pck")
        if str(pack.relative_to(bundle)) != fields["pack"]:
            raise RuntimeError("The bundle payload path does not match the candidate.")
        frozen_pack = scratch / pack.name
        shutil.copyfile(pack, frozen_pack)
        verify_hash(frozen_pack, fields["pack_sha256"])
        # Movie Maker reads the project window override before the capture scene enters the tree.
        (scratch / "override.cfg").write_text(
            f"[display]\nwindow/size/window_width_override={SIZE[0]}\nwindow/size/window_height_override={SIZE[1]}\n",
            encoding="utf-8",
        )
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
            raw = scratch / "gameplay.avi"
            make_avi_compatible(raw)
            run(["/usr/bin/avconvert", "--source", str(raw), "--preset", "Preset1920x1080", "--output", str(clip)], scratch, 180)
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
