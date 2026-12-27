"""DT-INS-22. Build a Finder candidate from the same-run release ZIP."""
import argparse
from html import escape
from importlib.metadata import distribution
import os
import shutil
from pathlib import Path
import subprocess
import sys
import tempfile

from tools.release import legal_notices, manifest, macos_package_smoke as smoke
from tools.release.macos_package_smoke import require
from tools.release.macos_reference_receipt import CLUB

FOLDER = "OpenRC Simulator"
VOLUME = "OpenRC Simulator Install"
GUIDE = "First open.html"


def layout(folder, guide):
    # hdiutil also needs partition, journal and filesystem space on the writable image.
    payload = sum(path.stat().st_size for path in folder.rglob("*") if path.is_file())
    mib = 1024 * 1024
    return {
        "size": f"{(payload + mib - 1) // mib + 512}m",
        "format": "UDZO", "compression_level": 9,
        "files": [str(folder), str(guide)],
        "symlinks": {"Applications": "/Applications"},
        "window_rect": ((120, 120), (640, 320)),
        "background": "builtin-arrow", "icon_size": 88,
        "icon_locations": {FOLDER: (136, 116), "Applications": (504, 116), GUIDE: (320, 223)},
    }


def inventory(root):
    require(root.is_dir() and not root.is_symlink(), "missing installation folder")
    result = {}
    for path in root.rglob("*"):
        require(not path.is_symlink(), f"unexpected payload link: {path}")
        if not path.is_dir():
            result[path.relative_to(root)] = (manifest.file_info(path, allow_empty=True),
                                              path.stat().st_mode & 0o111)
    return result


def check_mount(mount, expected, guide):
    require(os.readlink(mount / "Applications") == "/Applications", "wrong Applications link")
    require(manifest.file_info(mount / GUIDE) == manifest.file_info(guide), "first-open guide changed")
    require(inventory(mount / FOLDER) == expected, "mounted files or executable permissions changed")
    app = mount / FOLDER / "OpenRC Simulator.app"
    subprocess.run(["codesign", "--verify", "--deep", "--strict", app], check=True)
    if (mount / FOLDER / CLUB).exists():
        smoke.verify_club_signatures(mount / FOLDER)
    # Record local assessment separately. An ad-hoc candidate normally fails Gatekeeper.
    assessment = subprocess.run(["spctl", "--assess", "--type", "execute", "--verbose=4", app],
                                capture_output=True, text=True)
    result = {"exit": assessment.returncode, "output": assessment.stdout + assessment.stderr}
    # Apple reports separate signing and notarization failures on macOS 14+.
    checker = shutil.which("syspolicy_check")
    if checker:
        policy = subprocess.run([checker, "distribution", app, "--json"], capture_output=True, text=True)
        result["distribution"] = {"exit": policy.returncode, "output": policy.stdout,
                                  "diagnostics": policy.stderr}
    return result


def verify_image(image, mount, expected, guide):
    subprocess.run(["hdiutil", "verify", image], check=True)
    mount.mkdir()
    subprocess.run(["hdiutil", "attach", "-readonly", "-nobrowse", "-mountpoint", mount, image],
                   check=True)
    try:
        return check_mount(mount, expected, guide)
    finally:
        subprocess.run(["hdiutil", "detach", mount], check=True)


def volume_icon(root):
    source = Path(__file__).resolve()
    iconset = root / "OpenRC.iconset"
    iconset.mkdir()
    subprocess.run(["xcrun", "swift", source.with_name("macos_volume_icon.swift"),
                    source.parents[2] / "site/favicon.svg", iconset], check=True)
    icon = root / "OpenRC.icns"
    subprocess.run(["iconutil", "-c", "icns", "-o", icon, iconset], check=True)
    return str(icon)


def build(args):
    import dmgbuild

    archive, row, identity = smoke.validate_distribution(
        args.distribution, args.expected_commit, args.expected_run_id, args.expected_repository)
    require(identity["architectures"] == ["arm64", "x86_64"], "expected a Universal ZIP")
    legal_notices.verify_archive(archive, required=True)
    args.out.mkdir(parents=True, exist_ok=False)
    with tempfile.TemporaryDirectory(dir=args.out.parent) as tmp:
        root = Path(tmp)
        folder = root / FOLDER
        smoke.extract_verified(archive, folder, identity)
        expected = inventory(folder)
        guide = root / GUIDE
        # Retain the MIT notice for dmgbuild's bundled Finder arrow.
        package = distribution("dmgbuild")
        license_file = next(p for p in package.files if str(p).endswith("/licenses/LICENSE"))
        guide.write_text(Path(__file__).with_name("macos_first_open.html").read_text(encoding="utf-8")
                         + "<details><summary>Finder artwork · dmgbuild</summary><pre>"
                         + escape(license_file.read_text(encoding="utf-8")) + "</pre></details>", encoding="utf-8")
        options = layout(folder, guide)
        options["icon"] = volume_icon(root)
        image = root / archive.with_suffix(".dmg").name
        dmgbuild.build_dmg(str(image), VOLUME, settings=options)
        info = manifest.file_info(image)
        require(info["bytes"] < 2**31, "DMG reaches the 2 GiB asset limit")
        assessment = verify_image(image, root / "mounted", expected, guide)
        record = {"kind": "dmg", "target": "macos-universal", "filename": image.name, **info,
                  "source_zip_sha256": row["sha256"], "receipt_sha256": identity["receipt_sha256"],
                  "commit": args.expected_commit, "run_id": args.expected_run_id,
                  "repository": args.expected_repository, "signature": "ad-hoc, codesign verified",
                  "local_assessment": assessment, "qualified": False}
        manifest.write_new(args.out / "installers.json", manifest.json_text([record]))
        manifest.write_new(args.out / "SHA256SUMS", f'{info["sha256"]}  {image.name}\n')
        image.rename(args.out / image.name)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--distribution", type=Path, required=True)
    parser.add_argument("--out", type=Path, required=True)
    for field in ("commit", "run-id", "repository"):
        parser.add_argument("--expected-" + field, required=True)
    arguments = parser.parse_args()
    if sys.platform != "darwin":
        parser.error("building the disk image requires macOS")
    build(arguments)
