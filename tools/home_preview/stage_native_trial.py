"""Apply or restore a verified A/B trial in a disposable Godot import cache."""

import argparse
import hashlib
import json
import os
from pathlib import Path
import shutil
from tempfile import NamedTemporaryFile


def digest(path: Path) -> str:
    with path.open("rb") as source:
        result = hashlib.sha256()
        for block in iter(lambda: source.read(1024 * 1024), b""):
            result.update(block)
        return result.hexdigest()


def check(path: Path, expected: str) -> None:
    if digest(path) != expected:
        raise ValueError(f"Unexpected file contents: {path}")


def verified_copy(source: Path, target: Path, expected: str) -> None:
    # A failed copy leaves the old scene usable by the next player launch.
    with NamedTemporaryFile(dir=target.parent, delete=False) as temporary:
        path = Path(temporary.name)
    try:
        shutil.copyfile(source, path)
        check(path, expected)
        os.replace(path, target)
    finally:
        path.unlink(missing_ok=True)


def under(root: Path, resource: str, prefix: str) -> Path:
    if not resource.startswith("res://" + prefix + "/"):
        raise ValueError(f"Unexpected resource path: {resource}")
    path = (root / resource.removeprefix("res://")).resolve(strict=True)
    path.relative_to((root / prefix).resolve(strict=True))
    return path


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=("apply", "restore"))
    parser.add_argument("--disposable-app", type=Path, required=True)
    parser.add_argument("--verified-dir", type=Path, required=True)
    args = parser.parse_args()
    root = args.disposable_app.resolve(strict=True)
    trial = args.verified_dir.resolve(strict=True)
    receipt = json.loads((trial / "verified.json").read_text())
    if receipt["schema"] != 1 or not (root / "project.godot").is_file() or trial.is_relative_to(root):
        raise ValueError("Use an imported disposable app and separate scratch output.")
    source = under(root, receipt["asset"], "assets")
    imported = under(root, receipt["imported"], ".godot/imported")
    if source.suffix != ".glb" or imported.suffix != ".scn":
        raise ValueError("Expected a GLB and its imported scene.")
    check(source, receipt["source_sha256"])
    check(Path(str(source) + ".import"), receipt["import_sha256"])
    original = trial / "original.scn"
    if args.action == "apply":
        candidate = trial / "selected.scn"
        check(imported, receipt["scene_sha256"])
        check(candidate, receipt["artifact_sha256"])
        if original.exists():
            check(original, receipt["scene_sha256"])
        else:
            verified_copy(imported, original, receipt["scene_sha256"])
        verified_copy(candidate, imported, receipt["artifact_sha256"])
    else:
        check(imported, receipt["artifact_sha256"])
        verified_copy(original, imported, receipt["scene_sha256"])
    print(f"Home native textures {args.action}: {imported}")


if __name__ == "__main__":
    main()
