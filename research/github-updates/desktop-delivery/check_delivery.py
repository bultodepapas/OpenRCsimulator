"""Run offline publication and package checks with OpenRC's own test fixtures."""
from __future__ import annotations

import copy
import json
from pathlib import Path
import shutil
import sys

repo = Path(sys.argv[1] if len(sys.argv) > 1 else ".").resolve(strict=True)
sys.path.insert(0, str(repo / "tools/release"))

import manifest
import publish
import macos_reference_receipt as mac
from test_macos_reference_receipt import ReceiptTests
from test_manifest import WindowsPayloadTests


def must_refuse(label, action, expected):
    try:
        action()
    except ValueError as error:
        if expected not in str(error):
            raise
        print(f"PASS {label} refused ({error})")
        return
    raise AssertionError(label + " was unexpectedly accepted")


def publication():
    data = json.loads(Path(__file__).with_name("v053-assets.json").read_text(encoding="utf-8"))
    tag = data["tag_name"]
    release = {**data, "body": "fixture", "name": f"OpenRC Simulator {tag}",
               "draft": False, "prerelease": False}
    assets = manifest.artifact_names(tag) + [manifest.MANIFEST, manifest.ABI_REPORT, manifest.CHECKSUMS]
    publish.check_metadata(release, tag, "fixture", assets)
    print("PASS expected six release names and states")
    for suffix in ["windows-x86_64-setup.exe", "macos-universal.dmg", "linux-x86_64.AppImage"]:
        candidate = copy.deepcopy(release)
        name = f"openrc-simulator-{tag}-{suffix}"
        candidate["assets"].append({"name": name, "state": "uploaded"})
        must_refuse(suffix, lambda: publish.check_metadata(candidate, tag, "fixture", assets),
                    "release asset count differs")
    for entry in data["assets"]:
        if entry["name"].endswith(".zip"):
            size = entry["size"]
            print(f'{entry["name"]}  {size:,} bytes  {100 * size / 2**31:.2f}%  '
                  f'{(2**31 - size) / 2**20:.2f} MiB to GitHub boundary')


def windows():
    win = WindowsPayloadTests("test_matching_archive_passes")
    try:
        win.setUp()
        win.validate(win.archive())
        print("PASS original Windows fixture")
        original = win.exe
        win.exe += b"changed after finalization"
        must_refuse("changed EXE with original receipt", lambda: win.validate(win.archive()),
                    "differs from the qualified native package receipt")
        win.exe = original
        must_refuse("missing Windows DLL",
                    lambda: win.validate(win.archive(omit=(manifest.WINDOWS_KERNEL,))),
                    "omitted the executable or its native kernel")
    finally:
        win.doCleanups()


def macos():
    case = ReceiptTests("test_complete_bundle_binds_executable_pack_sidecar_signature_and_source")
    try:
        case.setUp()
        base = mac.verify(case.exe, "arm64")
        install = case.root / "Applications" / "OpenRC Simulator"
        install.mkdir(parents=True)
        moved = install / case.bundle.name
        shutil.copytree(case.bundle, moved)
        target = moved / case.exe.relative_to(case.bundle)
        must_refuse("Mac .app copied alone", lambda: mac.verify(target, "arm64"),
                    "missing or unsafe bundle receipt")
        shutil.copy2(case.receipt, install / case.receipt.name)
        if mac.verify(target, "arm64") != base:
            raise AssertionError("Mac identity changed")
        print("PASS same Mac identity after copying bundle and sibling receipt")
    finally:
        case.doCleanups()


if __name__ == "__main__":
    publication()
    windows()
    macos()
