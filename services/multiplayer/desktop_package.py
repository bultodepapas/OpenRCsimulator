"""Bind native Club artifacts to the checkout used for the desktop exports."""
import argparse
import hashlib
import json
from pathlib import Path
import re
import zipfile

WINDOWS_FILES = {"codec.dll", "codec.gdextension", "openrc_quiche.dll", "PLAY.md", "LICENSE",
                 "LICENSE.godot-cpp.md", "quiche-notices.zip", "build.json"}


def inventory(directory, platform, commit):
    if not re.fullmatch("[0-9a-f]{40}", commit) or directory.is_symlink() or not directory.is_dir():
        raise ValueError("Expected a checkout commit and a regular Club directory")
    files = {}
    for path in sorted(directory.rglob("*")):
        if path.is_symlink() or not (path.is_file() or path.is_dir()):
            raise ValueError("Unexpected link or special file in Club build")
        if path.is_dir() or path == directory / "build.json":
            continue
        if not path.stat().st_size:
            raise ValueError(f"Empty Club file {path}")
        with path.open("rb") as stream:
            files[path.relative_to(directory).as_posix()] = hashlib.file_digest(stream, "sha256").hexdigest()
    if platform == "windows":
        if files.keys() != WINDOWS_FILES - {"build.json"}:
            raise ValueError("Unexpected Windows Club inventory")
        with zipfile.ZipFile(directory / "quiche-notices.zip") as archive:
            receipt = json.loads(archive.read("quiche/receipt.json"))
            if (receipt["target"] != "x86_64-pc-windows-msvc"
                    or receipt["files"]["lib/openrc_quiche.dll"] != files["openrc_quiche.dll"]
                    or archive.testzip() is not None):
                raise ValueError("Mismatched Windows QUIC build")
    elif "codec.dylib" not in files:
        raise ValueError("Missing Mac Club library")
    # The Mac ZIP packager also checks Mach-O slices, notices and the QUIC receipt.
    return {"commit": commit, "files": files}


def check(directory, platform, commit, seal=False):
    build = inventory(directory, platform, commit)
    path = directory / "build.json"
    if seal:
        with path.open("x", encoding="utf-8", newline="\n") as stream:
            json.dump(build, stream, indent=2, sort_keys=True)
            stream.write("\n")
    elif json.loads(path.read_bytes()) != build:
        raise ValueError("Club files or commit differ from the native build")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=["seal", "verify"])
    parser.add_argument("directory", type=Path)
    parser.add_argument("--platform", required=True, choices=["windows", "macos"])
    parser.add_argument("--commit", required=True)
    args = parser.parse_args()
    check(args.directory, args.platform, args.commit, args.action == "seal")
