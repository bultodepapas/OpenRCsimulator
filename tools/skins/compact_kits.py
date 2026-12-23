"""Recompress Aircraft.blend in the stock skin kits without changing its content.

Blender saves with a fast zstd setting that cannot see repeats further apart than a few megabytes. The kits hold
large meshes and repeated packed images, so a long-window pass makes them much smaller. Blender opens the result
directly: the window stays within zstd's default decoder limit. Needs the zstd command-line tool.

    python3 tools/skins/compact_kits.py --output-dir /new/scratch/directory [family ...]
"""
import argparse
from concurrent.futures import ThreadPoolExecutor
import copy
import json
from pathlib import Path
import subprocess
import zipfile

ROOT = Path(__file__).resolve().parents[2]
REGISTRY = ROOT / "app/assets/skin-kit/models.json"
MODEL = "Aircraft.blend"
ZSTD_MAGIC = b"\x28\xb5\x2f\xfd"
WINDOW_LOG = 27  # 128 MiB, the largest window a default zstd decoder accepts


def _zstd(data, *arguments):
    return subprocess.run(["zstd", "-q", "-c", *arguments], input=data, stdout=subprocess.PIPE, check=True).stdout


def expand(blend):
    """The uncompressed .blend file, whichever way it was saved."""
    return _zstd(blend, "-d") if blend[:4] == ZSTD_MAGIC else blend


def compact(source, destination):
    """Write a kit whose model is recompressed; every other member keeps its bytes. Returns (old, new) sizes."""
    with zipfile.ZipFile(source) as incoming:
        members = incoming.infolist()
        contents = {info.filename: incoming.read(info) for info in members}
        comment = incoming.comment
    if len(contents) != len(members) or MODEL not in contents:
        raise ValueError(f"Invalid skin-kit inventory: {source}")
    raw = expand(contents[MODEL])
    if raw[:7] != b"BLENDER":
        raise ValueError(f"Not a Blender file: {source}")
    packed = _zstd(raw, "-19", f"--long={WINDOW_LOG}")
    if expand(packed) != raw:
        raise ValueError(f"Recompression changed the model: {source}")
    replacement = {**contents, MODEL: min(packed, contents[MODEL], key=len)}
    with zipfile.ZipFile(destination, "x") as outgoing:
        outgoing.comment = comment
        for info in members:
            outgoing.writestr(copy.copy(info), replacement[info.filename], compresslevel=9)
    with zipfile.ZipFile(destination) as result:
        if result.namelist() != [info.filename for info in members]:
            raise ValueError(f"Recompression changed the inventory: {source}")
        for name, content in replacement.items():
            if result.read(name) != content:
                raise ValueError(f"Recompression changed {name}: {source}")
    return source.stat().st_size, destination.stat().st_size


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("families", nargs="*", help="Family IDs (default: every registry entry)")
    parser.add_argument("--output-dir", type=Path, required=True, help="fresh directory outside the checkout")
    args = parser.parse_args()
    if args.output_dir.resolve().is_relative_to(ROOT):
        parser.error("write to external scratch, then review the resulting archives")
    models = json.loads(REGISTRY.read_text(encoding="utf-8"))["models"]
    args.output_dir.mkdir(parents=True)

    def run(family):
        source = ROOT / "app" / models[family]["kit"].removeprefix("res://")
        return family, *compact(source, args.output_dir / source.name)

    with ThreadPoolExecutor(3) as pool:
        results = list(pool.map(run, args.families or list(models)))
    for family, old, new in results:
        print(f"{family:30} {old:>12,} -> {new:>12,}")
    print(f"{len(results)} kits: {sum(r[1] for r in results):,} -> {sum(r[2] for r in results):,} bytes")


if __name__ == "__main__":
    main()
