"""Export and validate the local macOS and Windows x64 candidate on a Mac."""

import argparse
from contextlib import contextmanager
import json
import os
from pathlib import Path
import plistlib
import re
import shutil
import struct
import subprocess
import sys
from tempfile import TemporaryDirectory, mkdtemp
import zipfile

import macos_updates

from verify_desktop_launch import (
    release_member, sha256, unpack_macos_archive, verify_launch, verify_macos_archive, verify_macos_bundle,
)


ROOT = Path(__file__).resolve().parents[1]
PROJECT = ROOT / "godot"
MACOS_APP = "Wilderness Hunt.app"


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


@contextmanager
def candidate_output_lock(output):
    import fcntl

    directory = os.open(output, os.O_RDONLY)
    try:
        try:
            fcntl.flock(directory, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError as error:
            raise RuntimeError(f"Another build is writing candidate files in {output}.") from error
        yield
    finally:
        os.close(directory)


def make_macos_archive(bundle, archive, manifest):
    run(["/usr/bin/ditto", "-c", "-k", "--sequesterRsrc", "--keepParent", str(bundle), str(archive)])
    fields = manifest["macos"]
    fields.update(archive=archive.name, archive_sha256=sha256(archive))
    manifest["verification"]["macos_archive_executable"] = verify_macos_archive(archive, fields, manifest["version"])


def write_manifest(path, manifest):
    path.write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")


def publish_candidate_files(stage, output, names, *, replace_existing=False):
    if not replace_existing and any(os.path.lexists(output / name) for name in names):
        raise RuntimeError("One or more candidate outputs already exist.")
    backup = Path(mkdtemp(prefix=".wilderness-replaced-", dir=output)) if replace_existing else None
    saved = []
    published = []
    try:
        if backup is not None:
            for name in names:
                current = output / name
                if os.path.lexists(current):
                    current.rename(backup / name)
                    saved.append(name)
        for name in names:
            (stage / name).rename(output / name)
            published.append(name)
    except BaseException:
        try:
            for name in reversed(published):
                (output / name).rename(stage / name)
            for name in reversed(saved):
                (backup / name).rename(output / name)
        except OSError as error:
            recovery = f" Previous files are in {backup}." if backup is not None else ""
            raise RuntimeError(f"Could not restore candidate files in {output}.{recovery}") from error
        if backup is not None:
            backup.rmdir()
        raise
    if backup is not None:
        shutil.rmtree(backup)


def macos_app_running(bundle):
    if not os.path.lexists(bundle):
        return False
    with (bundle / "Contents" / "Info.plist").open("rb") as stream:
        info = plistlib.load(stream)
    executable = release_member(bundle / "Contents" / "MacOS", info["CFBundleExecutable"]).resolve()
    for command in source_output("/bin/ps", "-axww", "-o", "comm=").splitlines():
        name = command.strip()
        if name == executable.name:
            return True
        if name.endswith("/" + executable.name) and Path(name).resolve() == executable:
            return True
    return False


def publish_macos_candidate(stage, output, archives=()):
    if macos_app_running(output / MACOS_APP):
        if archives:
            publish_candidate_files(stage, output, archives, replace_existing=True)
        return False
    publish_candidate_files(stage, output, (*archives, MACOS_APP), replace_existing=True)
    return True


def install_macos(path, output):
    manifest = json.loads(path.read_text(encoding="utf-8"))
    fields = manifest["macos"]
    if fields["app"] != MACOS_APP:
        raise RuntimeError(f"The manifest must name {MACOS_APP}.")
    archive = release_member(path.parent, fields["archive"])
    output.mkdir(parents=True, exist_ok=True)
    with candidate_output_lock(output), unpack_macos_archive(archive, fields, directory=output) as bundle:
        verify_macos_bundle(bundle, fields, manifest["version"])
        if not publish_macos_candidate(bundle.parent, output):
            raise RuntimeError("The app is running. Quit it before installing the verified ZIP.")
    return output / MACOS_APP


def archive_existing_macos(path):
    manifest = json.loads(path.read_text(encoding="utf-8"))
    verification = manifest.get("verification") if isinstance(manifest, dict) else None
    if not isinstance(verification, dict) or "macos_executable" not in verification:
        raise RuntimeError("The original manifest needs a verified standalone macOS executable.")
    output = path.parent
    bundle = release_member(output, manifest["macos"]["app"])
    basename = f"Wilderness Hunt {manifest['version']}"
    archive = output / f"{basename} macOS.zip"
    portable_manifest = output / f"{basename} Portable Manifest.json"
    with candidate_output_lock(output), TemporaryDirectory(prefix=".wilderness-macos-", dir=output) as directory:
        if any(os.path.lexists(path) for path in (archive, portable_manifest)):
            raise RuntimeError("The portable macOS archive or manifest already exists.")
        stage = Path(directory)
        make_macos_archive(bundle, stage / archive.name, manifest)
        write_manifest(stage / portable_manifest.name, manifest)
        publish_candidate_files(stage, output, (archive.name, portable_manifest.name))
    return portable_manifest


def package(engine, output, sign_update_feed=False):
    version = project_version()
    basename = f"Wilderness Hunt {version}"
    windows_archive = f"{basename} Windows x64.zip"
    macos_archive = f"{basename} macOS.zip"
    manifest_name = f"{basename} Manifest.json"
    output.mkdir(parents=True, exist_ok=True)
    with candidate_output_lock(output), TemporaryDirectory(prefix=".wilderness-export-", dir=output) as directory:
        engine_version = source_output(str(engine), "--version")
        source_commit = source_output("git", "rev-parse", "HEAD")
        source_dirty = bool(source_output("git", "status", "--porcelain"))
        stage = Path(directory)
        godot = [str(engine), "--headless", "--path", str(PROJECT)]
        mac = stage / MACOS_APP
        archive = stage / windows_archive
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
        sparkle = macos_updates.embed(engine, mac, stage / "sparkle-sdk")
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
                "app": MACOS_APP, "architectures": architectures,
                "pack": str(pack.relative_to(mac)), "pack_sha256": sha256(pack),
                "executable_sha256": sha256(binary),
            },
            "windows": {
                "archive": windows_archive, "architecture": "x86_64",
                "archive_sha256": sha256(archive), "executable_sha256": sha256(win),
            },
        }
        make_macos_archive(mac, stage / macos_archive, manifest)
        files = [windows_archive, macos_archive, manifest_name]
        if sign_update_feed:
            macos_updates.sign_feed(sparkle, stage / macos_archive, version, stage / "appcast.xml")
            files.append("appcast.xml")
        write_manifest(stage / manifest_name, manifest)
        if not publish_macos_candidate(stage, output, files):
            print("The app is running. The verified archives and manifest are ready for later installation.", file=sys.stderr)
    return output / manifest_name


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    source = parser.add_mutually_exclusive_group(required=True)
    source.add_argument("--godot", type=Path, help="Export with this Godot editor executable")
    source.add_argument("--archive-existing-macos", type=Path, help="Add a portable Mac ZIP next to this candidate manifest")
    source.add_argument("--sign-existing-feed", type=Path, help="Sign a feed for the exact Mac ZIP in an existing candidate manifest")
    source.add_argument("--install-macos", type=Path, help="Install the verified Mac ZIP named by this manifest")
    parser.add_argument("--sign-update-feed", action="store_true", help="Generate the signed Sparkle feed alongside release archives")
    parser.add_argument("--output", type=Path, help="Directory for the exported or installed app (default: build)")
    args = parser.parse_args()
    if sys.platform != "darwin":
        parser.error("This command signs the macOS bundle, so it needs a Mac.")
    try:
        if args.sign_update_feed and not args.godot:
            parser.error("--sign-update-feed accompanies --godot; use --sign-existing-feed for an existing archive")
        if args.sign_existing_feed:
            path = args.sign_existing_feed.expanduser().resolve()
            data = json.loads(path.read_text(encoding="utf-8"))
            fields = data["macos"]
            archive = release_member(path.parent, fields["archive"])
            if sha256(archive) != fields["archive_sha256"]:
                raise ValueError("Mac ZIP checksum does not match the release manifest")
            destination = (args.output or path.parent).expanduser().resolve()
            destination.mkdir(parents=True, exist_ok=True)
            with candidate_output_lock(destination), TemporaryDirectory(dir=destination) as directory:
                stage = Path(directory)
                sdk = stage / "sdk"
                macos_updates.unpack_sdk(sdk)
                macos_updates.sign_feed(sdk / "bin", archive, data["version"], stage / "appcast.xml")
                (stage / "appcast.xml").replace(destination / "appcast.xml")
            print(destination / "appcast.xml")
            return
        if args.archive_existing_macos:
            if args.output:
                parser.error("The portable files are written next to the existing manifest.")
            print(archive_existing_macos(args.archive_existing_macos.expanduser().resolve()))
            return
        output = (args.output or ROOT / "build").expanduser().resolve()
        if args.install_macos:
            print(install_macos(args.install_macos.expanduser().resolve(), output))
            return
        engine = args.godot.expanduser().resolve()
        if not engine.is_file():
            parser.error(f"Godot executable does not exist: {engine}")
        print(package(engine, output, args.sign_update_feed))
    except (OSError, RuntimeError, ValueError, KeyError, TypeError, subprocess.SubprocessError) as error:
        parser.exit(1, f"Packaging failed: {error}\n")


if __name__ == "__main__":
    main()
