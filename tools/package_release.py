"""Export and validate the local macOS and Windows x64 candidate on a Mac."""

import argparse
import json
from pathlib import Path
import plistlib
import re
import shutil
import struct
import subprocess
import sys
from tempfile import TemporaryDirectory
import zipfile

from verify_desktop_launch import sha256, verify_launch


ROOT = Path(__file__).resolve().parents[1]
PROJECT = ROOT / "godot"


def run(command, log=None):
    if log is None:
        subprocess.run(command, cwd=ROOT, check=True)
        return
    with log.open("w", encoding="utf-8") as output:
        result = subprocess.run(command, cwd=ROOT, stdout=output, stderr=subprocess.STDOUT)
    if result.returncode != 0:
        print(log.read_text(encoding="utf-8", errors="replace"), file=sys.stderr)
        result.check_returncode()


def source_output(*arguments):
    return subprocess.check_output(arguments, cwd=ROOT, text=True).strip()


def project_version():
    settings = (PROJECT / "project.godot").read_text(encoding="utf-8")
    match = re.search(r'^config/version="(\d+\.\d+\.\d+)"$', settings, re.MULTILINE)
    if not match:
        raise RuntimeError("project.godot must specify the release version.")
    return match.group(1)


def verify_windows(executable):
    with executable.open("rb") as binary:
        if binary.read(2) != b"MZ":
            raise RuntimeError("The Windows export is missing its executable header.")
        binary.seek(60)
        offset, = struct.unpack("<I", binary.read(4))
        binary.seek(offset)
        signature, machine = struct.unpack("<4sH", binary.read(6))
        binary.seek(offset + 24)
        optional_magic, = struct.unpack("<H", binary.read(2))
        binary.seek(offset + 24 + 68)
        subsystem, = struct.unpack("<H", binary.read(2))
    if (signature, machine, optional_magic, subsystem) != (b"PE\0\0", 0x8664, 0x20B, 2):
        raise RuntimeError("The Windows export is not an x64 desktop executable.")


def package(engine, output):
    version = project_version()
    basename = f"Wilderness Hunt {version}"
    names = [basename + ".app", basename + " Windows x64.zip", basename + " Manifest.json"]
    output.mkdir(parents=True, exist_ok=True)
    existing = [name for name in names if (output / name).exists()]
    if existing:
        raise RuntimeError(f"These outputs already exist in {output}: {', '.join(existing)}")

    engine_version = source_output(str(engine), "--version")
    source_commit = source_output("git", "rev-parse", "HEAD")
    source_dirty = bool(source_output("git", "status", "--porcelain"))
    with TemporaryDirectory(prefix=".wilderness-export-", dir=output) as directory:
        stage = Path(directory)
        godot = [str(engine), "--headless", "--path", str(PROJECT)]
        mac = stage / names[0]
        archive = stage / names[1]
        win = stage / "Wilderness Hunt.exe"
        notices = stage / "THIRD_PARTY_NOTICES.txt"

        run([*godot, "--editor", "--import", "--quit", "--log-file", str(stage / "import-engine.log")], stage / "import.out")
        run([
            *godot, "--script", str(ROOT / "tools" / "collect_notices.gd"),
            "--log-file", str(stage / "notices-engine.log"), "--", str(notices),
        ], stage / "notices.out")
        notice_text = notices.read_text(encoding="utf-8")
        if "Godot Engine" not in notice_text or "SIL OPEN FONT LICENSE" not in notice_text:
            raise RuntimeError("Expected engine and bundled font notices.")

        run([*godot, "--export-release", "macOS", str(mac), "--log-file", str(stage / "mac-engine.log")], stage / "mac.out")
        resources = mac / "Contents" / "Resources"
        shutil.copy2(notices, resources / notices.name)
        run(["codesign", "--force", "--sign", "-", "--timestamp=none", str(mac)])
        run(["codesign", "--verify", "--deep", "--strict", str(mac)])
        with (mac / "Contents" / "Info.plist").open("rb") as plist:
            info = plistlib.load(plist)
        if info["CFBundleShortVersionString"] != version:
            raise RuntimeError("The Mac bundle version does not match the project.")
        binary = mac / "Contents" / "MacOS" / info["CFBundleExecutable"]
        architectures = source_output("lipo", "-archs", str(binary)).split()
        if set(architectures) != {"arm64", "x86_64"}:
            raise RuntimeError("The Mac export must include arm64 and x86_64.")
        pack, = resources.glob("*.pck")
        mac_launch = verify_launch(binary, version)

        run([*godot, "--export-release", "Windows x86_64", str(win), "--log-file", str(stage / "win-engine.log")], stage / "win.out")
        verify_windows(win)
        with zipfile.ZipFile(archive, "w", compression=zipfile.ZIP_DEFLATED, compresslevel=9) as release:
            release.write(win, win.name)
            release.write(notices, notices.name)
        with zipfile.ZipFile(archive) as release:
            if release.testzip() is not None:
                raise RuntimeError("The Windows archive failed its integrity check.")

        payload_probes = {}
        for label, payload in (("macos", pack), ("windows", win)):
            probes = stage / "probes" / label
            run([
                sys.executable, str(PROJECT / "tests" / "native_soak.py"),
                "--godot", str(engine), "--pack", str(payload), "--probe",
                "--output", str(probes),
            ], stage / f"{label}-probe.out")
            report, = probes.iterdir()
            proof = json.loads((report / "summary.json").read_text(encoding="utf-8"))
            if proof["last_event"]["version"] != version:
                raise RuntimeError(f"The {label} payload version does not match the project.")
            payload_probes[label] = proof["last_event"]

        manifest = {
            "version": version,
            "engine": engine_version,
            "source_commit": source_commit,
            "source_dirty": source_dirty,
            "verification": {
                "macos_executable": mac_launch,
                "payload_probes_on_macos": payload_probes,
            },
            "macos": {
                "app": names[0], "architectures": architectures,
                "pack": str(pack.relative_to(mac)), "pack_sha256": sha256(pack),
                "executable_sha256": sha256(binary),
            },
            "windows": {
                "archive": names[1], "architecture": "x86_64",
                "archive_sha256": sha256(archive), "executable_sha256": sha256(win),
            },
        }
        (stage / names[2]).write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
        for name in names:
            (stage / name).rename(output / name)
    return output / names[2]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", required=True, type=Path, help="Path to the Godot editor executable")
    parser.add_argument("--output", type=Path, default=ROOT / "build", help="Directory for the candidate files")
    args = parser.parse_args()
    engine = args.godot.expanduser().resolve()
    if sys.platform != "darwin":
        parser.error("This command signs the macOS bundle, so it needs a Mac.")
    if not engine.is_file():
        parser.error(f"Godot executable does not exist: {engine}")
    print(package(engine, args.output.expanduser().resolve()))


if __name__ == "__main__":
    main()
