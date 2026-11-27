"""Verify the shipped executable on its target operating system."""

import argparse
from contextlib import contextmanager
import hashlib
import json
from pathlib import Path
import plistlib
import shutil
import subprocess
import sys
from tempfile import TemporaryDirectory
import zipfile


PLATFORMS = {"darwin": "macOS", "win32": "Windows"}
MACOS_ARCHITECTURES = ("arm64", "x86_64")


def sha256(path):
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for block in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(block)
    return digest.hexdigest()


def verify_launch(executable, version, *, macos_arch=None):
    """Launch the actual export template with an isolated fresh profile."""
    platform = PLATFORMS[sys.platform]
    with TemporaryDirectory(prefix="wilderness-launch-") as directory:
        work = Path(directory)
        profile = work / "profile"
        profile.mkdir()
        log = work / "engine.log"
        command = [
            str(executable.resolve()), "--headless", "--audio-driver", "Dummy",
            "--log-file", str(log), "--", "--verify-launch", profile.as_posix(),
        ]
        if macos_arch:
            command = ["/usr/bin/arch", f"-{macos_arch}", *command]
        completed = subprocess.run(
            command, cwd=work, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
            text=True, encoding="utf-8", errors="replace", timeout=30,
        )
        engine_log = log.read_text(encoding="utf-8", errors="replace") if log.exists() else ""
        marker = profile / "launch.json"
        if completed.returncode or not marker.exists() or "SCRIPT ERROR:" in engine_log + completed.stdout:
            diagnostics = engine_log or completed.stdout
            raise RuntimeError(f"The exported {platform} executable could not start cleanly.\n{diagnostics[-4000:]}")
        report = json.loads(marker.read_text(encoding="utf-8"))
        expected = {"ok": True, "version": version, "platform": platform, "display": "headless"}
        if report != expected:
            raise RuntimeError(f"Unexpected response from the exported executable: {report!r}")
        if macos_arch:
            report["architecture"] = macos_arch
        return report


def verify_hash(path, expected):
    if sha256(path) != expected:
        raise RuntimeError(f"The checksum does not match the manifest for {path.name}.")


def release_member(folder, name):
    path = Path(name)
    if path.name != name or name in ("", ".", ".."):
        raise RuntimeError("Expected a single file name in the release manifest.")
    return folder / path


def verify_macos_bundle(bundle, fields, version, *, macos_arch=None):
    if macos_arch and macos_arch not in fields["architectures"]:
        raise RuntimeError(f"The manifest does not contain a {macos_arch} executable.")
    contents = bundle / "Contents"
    with (contents / "Info.plist").open("rb") as stream:
        info = plistlib.load(stream)
    if info["CFBundleShortVersionString"] != version:
        raise RuntimeError("The bundle version does not match the manifest.")
    pack, = (contents / "Resources").glob("*.pck")
    if str(pack.relative_to(bundle)) != fields["pack"]:
        raise RuntimeError("The bundle payload path does not match the manifest.")
    binary = release_member(contents / "MacOS", info["CFBundleExecutable"])
    verify_hash(pack, fields["pack_sha256"])
    verify_hash(binary, fields["executable_sha256"])
    subprocess.run(["/usr/bin/codesign", "--verify", "--deep", "--strict", str(bundle)], check=True)
    return verify_launch(binary, version, macos_arch=macos_arch)


@contextmanager
def unpack_macos_archive(archive, fields, *, directory=None):
    verify_hash(archive, fields["archive_sha256"])
    with TemporaryDirectory(prefix=".wilderness-macos-", dir=directory) as scratch:
        subprocess.run(["/usr/bin/ditto", "-x", "-k", str(archive), scratch], check=True)
        yield release_member(Path(scratch), fields["app"])


def verify_macos_archive(archive, fields, version, *, macos_arch=None):
    with unpack_macos_archive(archive, fields) as bundle:
        return verify_macos_bundle(bundle, fields, version, macos_arch=macos_arch)


def verify_manifest(path, *, macos_arch=None):
    manifest = json.loads(path.read_text(encoding="utf-8"))
    version = manifest["version"]
    if sys.platform == "darwin":
        fields = manifest["macos"]
        if "archive" in fields:
            archive = release_member(path.parent, fields["archive"])
            return verify_macos_archive(archive, fields, version, macos_arch=macos_arch)
        bundle = release_member(path.parent, fields["app"])
        return verify_macos_bundle(bundle, fields, version, macos_arch=macos_arch)

    if macos_arch:
        raise ValueError("A macOS architecture can only be selected on macOS.")
    fields = manifest["windows"]
    archive = release_member(path.parent, fields["archive"])
    verify_hash(archive, fields["archive_sha256"])
    with TemporaryDirectory(prefix="wilderness-windows-") as directory:
        binary = Path(directory) / "Wilderness Hunt.exe"
        with zipfile.ZipFile(archive) as exported:
            with exported.open(binary.name) as source, binary.open("wb") as target:
                shutil.copyfileobj(source, target)
        verify_hash(binary, fields["executable_sha256"])
        return verify_launch(binary, version)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("manifest", type=Path, help="Release manifest next to the downloaded package")
    parser.add_argument("--macos-arch", choices=MACOS_ARCHITECTURES, help="Select a specific slice from the macOS executable")
    args = parser.parse_args()
    if sys.platform not in PLATFORMS:
        parser.error("The packaged launch check runs on macOS or Windows.")
    try:
        report = verify_manifest(args.manifest.expanduser().resolve(), macos_arch=args.macos_arch)
    except (OSError, RuntimeError, ValueError, KeyError, TypeError, subprocess.SubprocessError, zipfile.BadZipFile) as error:
        parser.exit(1, f"Launch verification failed: {error}\n")
    print(json.dumps(report, ensure_ascii=False))


if __name__ == "__main__":
    main()
