"""Build a source-bound, minimal SceneryLoader component project, not the app.

Reads exact Git objects. Does not modify the source checkout, native admission,
owner assets, project.godot, app scripts, or runtime guards.
"""
from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path
import re
import shutil
import subprocess
import zipfile

SOURCE = "d2203ae6201db9bfaed8649d77181bb6d54869f0"
HERE = Path(__file__).resolve().parent
PRELOAD = re.compile(r'''preload\(\s*["']res://([^"']+)["']\s*\)''')


def git(repo: Path, *args: str) -> bytes:
    return subprocess.check_output(["git", *args], cwd=repo)


def digest(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def replace_once(text: str, old: str, new: str) -> str:
    if text.count(old) != 1:
        raise ValueError(f"expected exactly one source seam: {old!r}")
    return text.replace(old, new, 1)


def candidate(source: str) -> str:
    source = replace_once(source, 'extends RefCounted\n',
        'extends RefCounted\n\nconst TreeChunks = preload("res://probe/tree_chunks.gd")\n')
    source = replace_once(source, '\tvar trees := _tree_points(field)\n',
        '\tvar trees := _tree_points(field)\n\tvar tree_bounds := TreeChunks.build(trees)\n')
    source = replace_once(source,
        '_instances(errors, path, gd, group, geometry, profile, trees)',
        '_instances(errors, path, gd, group, geometry, profile, trees, tree_bounds)')
    source = replace_once(source,
        '\t\tprofile: Dictionary, trees: PackedVector2Array) -> void:',
        '\t\tprofile: Dictionary, trees: PackedVector2Array, tree_bounds: Dictionary) -> void:')
    source = replace_once(source,
        '_tree_clash(r[0], r[1], radius, trees, profile.tree_clearance_m)',
        '_tree_clash(r[0], r[1], radius, trees, profile.tree_clearance_m, tree_bounds)')
    original = '''static func _tree_clash(n: float, e: float, radius: float, trees: PackedVector2Array, clearance: float) -> bool:
\tvar p := Vector2(n, e)
\tvar r: float = radius + clearance
\tfor t: Vector2 in trees:
\t\tif p.distance_squared_to(t) < r * r:
\t\t\treturn true
\treturn false'''
    return replace_once(source, original,
        '''static func _tree_clash(n: float, e: float, radius: float, trees: PackedVector2Array, clearance: float, tree_bounds: Dictionary) -> bool:
\treturn TreeChunks.clash(n, e, radius, trees, clearance, tree_bounds)''')


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--repo", type=Path, default=Path.cwd())
    ap.add_argument("--out", type=Path, required=True)
    args = ap.parse_args()
    repo, out = args.repo.resolve(), args.out.resolve()
    if out.exists():
        raise ValueError("output must be fresh")
    fixture = out / "fixture"
    fixture.mkdir(parents=True)
    queue = ["app/scenery/scenery_loader.gd", "app/data/field_loader.gd",
        "app/data/fields/default.json", "app/data/scenery/default.json"]
    queue += git(repo, "ls-tree", "-r", "--name-only", SOURCE,
        "app/assets/scenery/aircraft").decode().splitlines()
    queue = [p for p in queue if not p.endswith(".res")]
    files = {}
    while queue:
        p = queue.pop()
        if p in files:
            continue
        data = git(repo, "show", f"{SOURCE}:{p}")
        blob = hashlib.sha1(b"blob " + str(len(data)).encode() + b"\0" + data).hexdigest()
        expected = git(repo, "rev-parse", f"{SOURCE}:{p}").decode().strip()
        if blob != expected:
            raise ValueError(f"Git blob mismatch: {p}")
        dest = fixture / p.removeprefix("app/")
        dest.parent.mkdir(parents=True, exist_ok=True)
        dest.write_bytes(data)
        files[p] = {"git_blob": blob, "sha256": digest(data), "bytes": len(data)}
        if p.endswith(".gd"):
            queue.extend("app/" + d for d in PRELOAD.findall(data.decode()))
    original = fixture / "scenery/scenery_loader.gd"
    derived = fixture / "scenery/scenery_loader_candidate.gd"
    derived.write_text(candidate(original.read_text()), encoding="utf-8", newline="\n")
    (fixture / "project.godot").write_text('''config_version=5
[application]
config/name="OpenRC isolated scenery component discriminator"
config/features=PackedStringArray("4.8", "GL Compatibility")
[rendering]
renderer/rendering_method="gl_compatibility"
renderer/rendering_method.mobile="gl_compatibility"
''', encoding="utf-8")
    (fixture / "probe").mkdir()
    for name in ["tree_chunks.gd", "probe.gd"]:
        shutil.copyfile(HERE / name, fixture / "probe" / name)
    (fixture / "probe/invalid.json").write_text('{"broken":', encoding="utf-8")
    inputs = {p.relative_to(fixture).as_posix(): {"sha256": digest(p.read_bytes()),
        "bytes": p.stat().st_size} for p in sorted(fixture.rglob("*")) if p.is_file()}
    manifest = {"schema": "openrc-scenery-component-inputs-v1", "source_commit": SOURCE,
        "experiment_commit": git(repo, "rev-parse", "HEAD").decode().strip(),
        "scope": "Minimal imported component project; no app, native flight, audio, GPU or package qualification",
        "pinned_engine": "4.8.beta2.official.cafc17a19", "source_files": files,
        "fixture_files": inputs, "candidate_sha256": digest(derived.read_bytes()),
        "source_app_tree": git(repo, "rev-parse", f"{SOURCE}:app").decode().strip(),
        "source_assets_tree": git(repo, "rev-parse", f"{SOURCE}:assets").decode().strip()}
    (out / "inputs.json").write_text(json.dumps(manifest, indent=2) + "\n")
    with zipfile.ZipFile(out / "source.zip", "w", zipfile.ZIP_DEFLATED, compresslevel=6) as archive:
        for p in sorted(fixture.rglob("*")):
            if p.is_file():
                archive.write(p, "fixture/" + p.relative_to(fixture).as_posix())
        for p in sorted(HERE.iterdir()):
            if p.is_file():
                archive.write(p, "harness/" + p.name)
    print(json.dumps({"source_files": len(files), "source_bytes": sum(v["bytes"] for v in files.values()),
        "out": str(out), "source_zip_sha256": digest((out / "source.zip").read_bytes())}))


if __name__ == "__main__":
    main()
