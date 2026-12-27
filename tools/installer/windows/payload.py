#!/usr/bin/env python3
"""Extract a checked Windows ZIP or compare the entire portable/installed game against it."""
from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path, PureWindowsPath
import shutil
import stat
import sys
import zipfile

sys.path.insert(0, str(Path(__file__).resolve().parents[3]))
from tools.release import legal_notices, manifest
from services.multiplayer.desktop_package import WINDOWS_FILES
from tools.release.manifest import require

# These are also the only paths that may enter the Inno script or be overwritten
# on repair. Changes to the distribution layout need a reviewed upgrade path.
FILES = {manifest.WINDOWS_EXECUTABLE, "openrc_ground_vehicle.dll", *manifest.WINDOWS_KERNEL_FILES,
         *("experimental-club/" + name for name in WINDOWS_FILES),
         *(legal_notices.PREFIX + name for name in legal_notices.FILENAMES)}
DIRECTORIES = {"experimental-club", "legal", "native", "native/kernel"}
RECEIPT = "native/kernel/package-receipt.json"


def check_inventory(package: zipfile.ZipFile) -> None:
    # Also checks original names before zipfile normalization, parent aliases,
    # Unix links/special files and all legal notice hashes.
    legal_notices.verify_archive(package, required=True)
    names = package.namelist()
    require(len(names) == len(set(names)), "duplicate Windows ZIP member")
    for entry in package.infolist():
        name = entry.filename
        require(not entry.external_attr & stat.FILE_ATTRIBUTE_REPARSE_POINT
                and not entry.flag_bits & 1
                and entry.compress_type in (zipfile.ZIP_STORED, zipfile.ZIP_DEFLATED),
                f"unsupported Windows ZIP member: {name!r}")
        if entry.is_dir():
            require(name[:-1] in DIRECTORIES and entry.file_size == 0, f"unexpected directory: {name!r}")
        else:
            require(name in FILES, f"unexpected Windows ZIP file: {name!r}")
            limit = 4 << 30 if name == manifest.WINDOWS_EXECUTABLE else 128 << 20
            require(0 < entry.file_size <= limit, f"invalid Windows ZIP member size: {name}")
    require(FILES <= set(names), f"missing Windows ZIP files: {sorted(FILES - set(names))}")
    require(package.getinfo(RECEIPT).file_size <= 1 << 20, "oversized Windows native receipt")


def extract(archive: Path, tree: Path) -> None:
    """Reject unexpected paths before creating anything in the destination."""
    with zipfile.ZipFile(archive) as package:
        check_inventory(package)
        tree.mkdir(parents=True, exist_ok=False)
        for name in sorted(FILES):
            path = tree / name
            path.parent.mkdir(parents=True, exist_ok=True)
            with package.open(name) as source, path.open("xb") as target:
                shutil.copyfileobj(source, target, length=1 << 20)
            require(path.stat().st_size == package.getinfo(name).file_size, f"short extraction: {name}")


def check_tree(tree: Path) -> None:
    # Never descend through a junction, including one at the game root.
    for directory in ["", *sorted(DIRECTORIES)]:
        path = tree / directory
        info = path.lstat()
        require(stat.S_ISDIR(info.st_mode)
                and not getattr(info, "st_file_attributes", 0) & stat.FILE_ATTRIBUTE_REPARSE_POINT,
                f"unsafe game directory: {path}")
        expected = {Path(name).name for name in FILES | DIRECTORIES if Path(name).parent == Path(directory)}
        actual = {child.name for child in path.iterdir()}
        require(actual == expected, f"unexpected or missing game entries in {path}: {sorted(actual ^ expected)}")
    for name in FILES:
        info = (tree / name).lstat()
        require(stat.S_ISREG(info.st_mode) and info.st_nlink == 1
                and not getattr(info, "st_file_attributes", 0) & stat.FILE_ATTRIBUTE_REPARSE_POINT,
                f"unsafe game file: {name}")


def write_include(include: Path, tree: Path, digests: dict[str, str]) -> None:
    root = tree.resolve(strict=True)
    require(not include.resolve().is_relative_to(root), "Inno include must stay outside the game")
    require(not any(c in '"{}*?' or ord(c) < 32 for c in str(root)), "unsafe Inno source path")
    with include.open("x", encoding="utf-8-sig", newline="\n") as stream:
        for name, digest in digests.items():
            destination = PureWindowsPath("{app}", "incoming") / PureWindowsPath(name).parent
            stream.write(f'Source: "{root / name}"; DestDir: "{destination}"; Flags: ignoreversion uninsneveruninstall; '
                         f"AfterInstall: VerifyPayload('{digest}')\n")


def verify(archive: Path, tree: Path, include: Path | None = None) -> dict[str, str]:
    """Verify the exact game tree and optionally emit the contents of Inno's [Files] section."""
    digests = {}
    with zipfile.ZipFile(archive) as package:
        check_inventory(package)
        check_tree(tree)
        for name in sorted(FILES):
            with package.open(name) as source:
                digest = hashlib.sha256()
                for chunk in iter(lambda: source.read(1 << 20), b""):
                    digest.update(chunk)
            digests[name] = digest.hexdigest()
            require(manifest.file_info(tree / name) == {"sha256": digests[name],
                                                        "bytes": package.getinfo(name).file_size},
                    f"game file differs from Windows ZIP: {name}")
        receipt = json.loads(package.read(RECEIPT), object_pairs_hook=manifest.unique_object)
        require(isinstance(receipt, dict) and receipt.get("format") == "openrc-native-kernel-package-artifact v1"
                and receipt.get("platform") == "windows"
                and receipt.get("executable_sha256") == digests[manifest.WINDOWS_EXECUTABLE]
                and receipt.get("native_binary_sha256") == digests[manifest.WINDOWS_KERNEL],
                "Windows native receipt differs from the game")
    if include is not None:
        write_include(include, tree, digests)
    return digests


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive", type=Path)
    parser.add_argument("tree", type=Path)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--extract", action="store_true", help="unpack into a fresh directory")
    mode.add_argument("--include", type=Path, help="emit explicit Inno [Files] entries after comparison")
    args = parser.parse_args()
    try:
        if args.extract:
            extract(args.archive, args.tree)
            print(f"Extracted {len(FILES)} Windows files into {args.tree}")
        else:
            digests = verify(args.archive, args.tree, args.include)
            print(f"Verified {len(digests)} Windows files against {args.archive.name}")
    except (OSError, ValueError, zipfile.BadZipFile) as error:
        parser.exit(1, f"Windows payload: {error}\n")


if __name__ == "__main__":
    main()
