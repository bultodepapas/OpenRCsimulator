"""X-PERC-9.5. Wrap verified desktop ZIPs from one CI run without re-exporting the game."""

import argparse
from hashlib import sha256
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
from zipfile import ZipFile

from tools.godot.run_checked import run_checked
from tools.release import legal_notices, manifest
from tools.release.manifest import require
from tools.telemetry.release_gate import pack_entries
from tools.vr import pilot_kit, portable_kit as kit

LIBRARIES = {"linux": "libopenrc_vr_exit.so", "windows": "openrc_vr_exit.dll"}
CHECKSUMS = "SHA256SUMS.txt"


def filename(version, platform):
    require(manifest.VERSION.fullmatch(version) and platform in LIBRARIES, "Invalid VR package identity")
    return f"OpenRC-VR-{version}-{platform}-x86_64.zip"


def verify_game(stream, size, source, library, pin):
    build = b"build_info.json"
    descriptor = b"native/vr_exit/vr_exit.gdextension"
    scene = b"app_state/vr_hangar.tscn.remap"
    offset, entries = pack_entries(stream, size, {build: 4096, descriptor: 4096, scene: 4096})
    require(offset and entries.get(scene) and b"res://" + library.encode() in entries.get(descriptor, b""),
            "Missing embedded Hangar scene or platform descriptor")
    info = json.loads(entries[build], object_pairs_hook=manifest.unique_object)
    require(info.get("format") == "openrc-build v1" and info.get("dirty") is False and "variant" not in info
            and info.get("commit") == source["commit"] and info.get("describe") == source["version"]
            and info.get("commit_date") == source["commit_date"], "Wrong desktop build in VR package")
    require(info.get("vr_bridge_sha256") == pin, "VR library differs from the desktop export pin")


def assemble(original, target, inputs, source, platform):
    """Verify every inherited file, including native receipts, against the desktop ZIP."""
    exe = kit.DESKTOP[platform]
    library = LIBRARIES[platform]
    bridge = inputs / platform
    extra = kit.additions(platform, inputs, desktop_version=source["version"])
    for name in (library, "LICENSE.godot-cpp.md", "LICENSE.OpenXR-SDK"):
        path = bridge / name
        require(path.is_file() and not path.is_symlink() and path.stat().st_size, f"Missing VR dependency {name}")
        extra["OpenRC/" + name] = path.read_bytes()
    pin = sha256(extra["OpenRC/" + library]).hexdigest()
    require(sha256(extra["OpenRC/LICENSE.OpenXR-SDK"]).hexdigest() == pilot_kit.NOTICES["LICENSE.OpenXR-SDK"],
            "Unexpected OpenXR license")
    expected = {}
    with ZipFile(original) as desktop:
        legal_notices.verify_archive(desktop, required=True)
        names = desktop.namelist()
        require(exe in names and "native/kernel/package-receipt.json" in names, "Incomplete native desktop game")
        require(not any(name.casefold().startswith(("app_state/", "controllers/")) for name in names),
                "Loose resources could shadow the embedded Hangar")
        for entry in desktop.infolist():
            with desktop.open(entry) as stream:
                if entry.filename == exe:
                    # Avoid repeated backward seeks in a multi-GiB compressed executable.
                    with tempfile.TemporaryFile(dir=target.parent) as game:
                        shutil.copyfileobj(stream, game, 1024 * 1024)
                        verify_game(game, entry.file_size, source, library, pin)
                        game.seek(0)
                        digest = pilot_kit.digest(game)
                else:
                    digest = pilot_kit.digest(stream)
                expected[kit.program_path(entry.filename)] = digest
        receipt = json.loads(desktop.read("native/kernel/package-receipt.json"))
        require(receipt["executable_sha256"] == expected["OpenRC/" + exe], "Desktop executable and receipt differ")
    record = dict(format="openrc-vr-companion v1", version=source["version"], commit=source["commit"],
                  platform=platform, desktop=original.name, desktop_sha256=kit.digest(original),
                  executable_sha256=receipt["executable_sha256"], vr_bridge_sha256=pin)
    extra["VR-BUILD.json"] = manifest.json_text(record).encode()
    with tempfile.TemporaryDirectory(dir=target.parent) as scratch:
        staged = Path(scratch) / "portable.zip"
        shutil.copyfile(original, staged)
        kit.relocate(staged, names)
        kit.append_files(staged, extra, expected)
        require(staged.stat().st_size < manifest.ASSET_LIMIT, "VR ZIP exceeds the release asset limit")
        kit.verify(staged, expected, platform, linux_exe=kit.DESKTOP["linux"])
        target.hardlink_to(staged)


def checksums(directory, version):
    return "".join(f"{kit.digest(directory / name)}  {name}\n"
                   for name in (filename(version, platform) for platform in LIBRARIES))


def build(directory, inputs, output):
    tag = os.environ["GITHUB_REF_NAME"] if os.environ["GITHUB_REF_TYPE"] == "tag" else None
    data = manifest.verify(directory, expected_tag=tag, expected_commit=os.environ["GITHUB_SHA"],
                           expected_run_id=os.environ["GITHUB_RUN_ID"],
                           expected_repository=os.environ["GITHUB_REPOSITORY"], expected_format=manifest.FORMAT)
    source = data["source"]
    require(source["dirty"] is False and source["tag"] == tag, "Expected a clean same-run desktop export")
    version = source["version"]
    output.mkdir()
    for platform in LIBRARIES:
        name = f"openrc-simulator-{version}-{platform}-x86_64.zip"
        assemble(directory / name, output / filename(version, platform), inputs, source, platform)
    content = checksums(output, version).encode("ascii")
    (output / CHECKSUMS).write_bytes(content)
    print(content.decode("ascii"), end="")
    with open(os.environ["GITHUB_OUTPUT"], "a", encoding="ascii") as stream:
        print(f"version={version}", file=stream)
        print("sums=" + sha256(content).hexdigest(), file=stream)


def smoke(directory, version, expected_sums, commit):
    platform = "windows" if os.name == "nt" else "linux"
    name = filename(version, platform)
    target = directory / name
    sums = (directory / CHECKSUMS).read_bytes()
    require(sha256(sums).hexdigest() == expected_sums and
            f"{kit.digest(target)}  {name}" in sums.decode("ascii").splitlines(), "Unverified VR smoke input")
    with tempfile.TemporaryDirectory(prefix="OpenRC VR ") as scratch:
        folder = Path(scratch)
        with ZipFile(target) as package:
            legal_notices.verify_archive(package, required=True)
            package.extractall(folder)
        command = (["cmd.exe", "/d", "/c", "call", ".\\" + kit.START[platform]]
                   if platform == "windows" else ["sh", kit.START[platform]])
        subprocess.run([*command, "check"], cwd=folder, check=True, timeout=30)
        profile = folder / "profile"
        profile.mkdir()
        os.environ.update(OPENRC_TELEMETRY_DISABLE="1", OPENRC_VR_HANGAR="1",
                          APPDATA=str(profile), XDG_DATA_HOME=str(profile))
        exe = folder / "OpenRC" / kit.DESKTOP[platform]
        result = run_checked([str(exe), "--headless", "--audio-driver", "Dummy", "--xr-mode", "off",
                              "--", "--vr-check"], timeout=240, required=["VR_HANGAR package verified " + commit],
                             label="vr-package")
        require(result["ok"] and result["complete"], f"VR game smoke failed. See {result['log']}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("mode", choices=["build", "smoke"])
    args = parser.parse_args()
    if args.mode == "build":
        build(Path("dist"), Path("vr-input"), Path("vr-output"))
    else:
        smoke(Path("vr-output"), os.environ["VR_VERSION"], os.environ["VR_SUMS"], os.environ["GITHUB_SHA"])
