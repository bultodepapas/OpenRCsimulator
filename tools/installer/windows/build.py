"""Compile the offline Setup from a checked, already qualified portable game."""
from __future__ import annotations

import argparse
import os
from pathlib import Path, PureWindowsPath
import re
import shutil
import subprocess
import urllib.request

if __package__:
    from . import payload
else:
    import payload

from tools.release import manifest
from tools.release.manifest import require

HERE = Path(__file__).resolve().parent


def order_key(tag: str) -> str:
    """ASCII ordinal key matching update_check.gd (including rc7 < rc10 < stable)."""
    match = manifest.TAG.fullmatch(tag)
    require(match and len(tag) <= 160, "invalid Setup tag")

    def number(digits):
        canonical = digits.lstrip("0") or "0"
        return f"{len(canonical):03}{canonical}"

    key = "".join(number(part) for part in match[1].split("."))
    if not match[2]:
        return key + "S"
    key += "P"
    for part in match[2][1:].split("."):
        key += "A" if part.isdigit() else "B"
        for run in re.findall(r"[0-9]+|[A-Za-z]+", part):
            key += "0" + number(run) if run.isdigit() else run
        key += "!"
    return key


def compiler(work: Path) -> Path:
    pin = manifest.read_json(HERE / "compiler.json")
    version = pin["version"]
    require(re.fullmatch(r"\d+\.\d+\.\d+", version), "invalid Inno version")
    filename = f"innosetup-{version}-x64.exe"
    url = f"https://github.com/jrsoftware/issrc/releases/download/is-{version.replace('.', '_')}/{filename}"
    download = work / filename
    with urllib.request.urlopen(url, timeout=120) as source, download.open("xb") as target:
        shutil.copyfileobj(source, target)
    require(manifest.file_info(download)["sha256"] == pin["sha256"], "Inno compiler download differs from pin")
    home = work / "inno"
    subprocess.run([download, "/VERYSILENT", "/CURRENTUSER", "/NORESTART", "/SUPPRESSMSGBOXES",
                    "/NOICONS", f"/DIR={home}", f"/LOG={work / 'compiler.log'}"], check=True, timeout=180)
    return home / "ISCC.exe"


def prepare(archive: Path, tree: Path, work: Path, tag: str, version: str | None = None) -> Path:
    key = order_key(tag)
    require(archive.name == manifest.artifact_names(version or tag)[1], "wrong Windows archive name")
    digest = manifest.file_info(archive)["sha256"]
    work.mkdir(parents=True)
    payload.verify(archive, tree, work / "files.iss")
    for name in ("setup.iss", "openrc.ico"):
        shutil.copyfile(HERE / name, work / name)
    # The uninstaller and recovery code share exactly the same closed inventory.
    files = [str(PureWindowsPath(name)) for name in sorted(payload.FILES)]
    dirs = [str(PureWindowsPath(name)) for name in sorted(payload.DIRECTORIES, reverse=True)]
    with (work / "inventory.iss").open("x", encoding="ascii") as out:
        for name in files:
            print(f"Files.Add('{name}');", file=out)
        for name in dirs:
            print(f"Dirs.Add('{name}');", file=out)
    with (work / "identity.iss").open("x", encoding="ascii") as out:
        print(f'#define Tag "{tag}"', f'#define Numeric "{tag[1:].split("-")[0]}"',
              f'#define OrderKey "{key}"', f'#define ZipDigest "{digest}"',
              f'#define OutputName "{Path(manifest.setup_name(tag)).stem}"', sep="\n", file=out)
    return work / "setup.iss"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive", type=Path)
    parser.add_argument("tree", type=Path)
    parser.add_argument("work", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    data = manifest.read_json(args.archive.parent / manifest.MANIFEST)
    manifest.validate_metadata(data)
    source, row = data["source"], data["artifacts"][1]
    require(data["format"] == manifest.FORMAT and source["commit"] == os.environ["GITHUB_SHA"]
            and not source["dirty"] and row["filename"] == args.archive.name
            and row["sha256"] == manifest.file_info(args.archive)["sha256"], "unexpected Windows export")
    # Branch builds exercise the wizard but never produce a publication record.
    tag = source["tag"] or f'v{source["application_version"]}-ci.{source["commit"][:12]}'
    work = args.work.resolve()
    script = prepare(args.archive, args.tree, work, tag, source["version"])
    args.output.mkdir(parents=True)
    subprocess.run([compiler(work), "/Qp", f"/O{args.output.resolve()}", script], check=True)
    for asset in (args.archive, args.output / manifest.setup_name(tag)):
        size = asset.stat().st_size
        remaining = manifest.ASSET_LIMIT - size
        print(f"{asset.name}: {size} bytes, {remaining} bytes to exclusive limit")
        require(0 < size < manifest.ASSET_LIMIT, "Windows download outside hosting limits")
        if size * 10 >= manifest.ASSET_LIMIT * 9:
            print(f"::warning::{asset.name} has less than 10% headroom")


if __name__ == "__main__":
    main()
