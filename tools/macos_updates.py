"""Build the in-process Godot/Sparkle bridge and sign the Mac release feed."""
from pathlib import Path
import hashlib
import os
import plistlib
import shutil
import subprocess
import urllib.request
from urllib.parse import quote
import xml.etree.ElementTree as ET

SDK_VERSION = "2.10.1"
SDK_SHA256 = "1a856d2a9edb8e628de88121d7be04cf0e2167f8641650b78fca00b14244cf27"
ACCOUNT = "com.tmjwjx.wildernesshunt.updates"
PUBLIC_KEY = "3AnA18p/wKfQYT5VZ7PH9uQPtxpZX3eYqLnyhuBPVFk="
RELEASES = "https://github.com/tmjwjx/wilderness-hunt/releases"
NS = "http://www.andymatuschak.org/xml-namespaces/sparkle"


def unpack_sdk(work):
    work.mkdir()
    archive = work / "Sparkle.tar.xz"
    local = os.environ.get("SPARKLE_ARCHIVE")
    if local:
        shutil.copyfile(local, archive)
    else:
        url = f"https://github.com/sparkle-project/Sparkle/releases/download/{SDK_VERSION}/Sparkle-{SDK_VERSION}.tar.xz"
        with urllib.request.urlopen(url, timeout=60) as source, archive.open("wb") as target:
            shutil.copyfileobj(source, target)
    if hashlib.sha256(archive.read_bytes()).hexdigest() != SDK_SHA256:
        raise ValueError("Sparkle SDK checksum mismatch")
    subprocess.run(["tar", "-xf", archive, "-C", work], check=True)


def embed(engine, app, work):
    unpack_sdk(work)
    frameworks = app / "Contents/Frameworks"
    frameworks.mkdir(exist_ok=True)
    framework = frameworks / "Sparkle.framework"
    subprocess.run(["ditto", work / "Sparkle.framework", framework], check=True)
    subprocess.run([engine, "--headless", "--dump-gdextension-interface", "--log-file", work/"header.log"], cwd=work, check=True)
    library = frameworks / "HuntUpdates.dylib"
    subprocess.run(["xcrun", "clang", "-fobjc-arc", "-dynamiclib", "-arch", "arm64", "-arch", "x86_64",
                    "-mmacosx-version-min=12.0", "-I", work, "-F", frameworks, "-framework", "Sparkle",
                    "-framework", "AppKit", "-Wl,-rpath,@loader_path", Path(__file__).parent/"macos/hunt_updater.m",
                    "-o", library], check=True)
    subprocess.run(["codesign", "--force", "--sign", "-", library], check=True)
    (app/"Contents/Resources/HuntUpdates.gdextension").write_text(
        '[configuration]\nentry_symbol="hunt_updates_init"\ncompatibility_minimum="4.7"\n'
        '[libraries]\nmacos="../Frameworks/HuntUpdates.dylib"\n')
    plist = app / "Contents/Info.plist"
    with plist.open("rb") as stream:
        info = plistlib.load(stream)
    info.update(SUPublicEDKey=PUBLIC_KEY, SUFeedURL=f"{RELEASES}/latest/download/appcast.xml",
                SUEnableAutomaticChecks=False, SUAllowsAutomaticUpdates=False,
                CFBundleVersion=info["CFBundleShortVersionString"], SURequireSignedFeed=True, SUVerifyUpdateBeforeExtraction=True)
    with plist.open("wb") as stream:
        plistlib.dump(info, stream)
    shutil.copy2(work/"LICENSE", app/"Contents/Resources/Sparkle-LICENSE.txt")
    return work/"bin"


def sign_feed(tools, archive, version, path, download_url=None):
    public = subprocess.check_output([tools/"generate_keys", "--account", ACCOUNT, "-p"], text=True).strip()
    if public != PUBLIC_KEY:
        raise ValueError("Release signing key does not match the public key in the app")
    signer = [tools/"sign_update", "--account", ACCOUNT]
    signature = subprocess.check_output([*signer, "-p", archive], text=True).strip()
    subprocess.run([*signer, "--verify", archive, signature], check=True)
    ET.register_namespace("sparkle", NS)
    root = ET.Element("rss", version="2.0")
    channel = ET.SubElement(root, "channel")
    ET.SubElement(channel, "title").text = "洪荒猎场"
    item = ET.SubElement(channel, "item")
    ET.SubElement(item, "title").text = f"洪荒猎场 {version}"
    ET.SubElement(item, f"{{{NS}}}version").text = version
    ET.SubElement(item, f"{{{NS}}}shortVersionString").text = version
    ET.SubElement(item, f"{{{NS}}}minimumSystemVersion").text = "12.0"
    ET.SubElement(item, "description").text = os.environ.get("HUNT_RELEASE_NOTES", f"洪荒猎场 {version}")
    # GitHub normalizes spaces in release asset names to dots.
    name = archive.name.replace(" ", ".")
    ET.SubElement(item, "enclosure", {"url": download_url or f"{RELEASES}/download/v{version}/{quote(name)}",
                  "length": str(archive.stat().st_size), "type": "application/octet-stream", f"{{{NS}}}edSignature": signature})
    ET.indent(root)
    ET.ElementTree(root).write(path, encoding="utf-8", xml_declaration=True)
    subprocess.run([*signer, path], check=True)
    subprocess.run([*signer, "--verify", path], check=True)
