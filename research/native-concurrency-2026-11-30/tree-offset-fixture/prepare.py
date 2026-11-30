"""Stage unmodified public loaders and collision-world dependencies for a tiny diagnostic."""
from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path
import re
import shutil
import subprocess

SOURCE = "d2203ae6201db9bfaed8649d77181bb6d54869f0"
HERE = Path(__file__).resolve().parent


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo", type=Path, default=Path.cwd())
    parser.add_argument("--out", type=Path, required=True)
    args = parser.parse_args()
    repo, out = args.repo.resolve(), args.out.resolve()
    if out.exists():
        raise ValueError("fresh output required")
    project = out / "fixture"
    project.mkdir(parents=True)
    def git(*command: str) -> bytes:
        return subprocess.check_output(["git", *command], cwd=repo)
    queue = ["app/data/field_loader.gd", "app/scenery/scenery_loader.gd", "app/scenery/collision_world.gd",
        "app/assets/landscape/vegetation/catalog.json"]
    manifest = {}
    while queue:
        path = queue.pop()
        if path in manifest:
            continue
        data = git("show", f"{SOURCE}:{path}")
        blob = hashlib.sha1(b"blob " + str(len(data)).encode() + b"\0" + data).hexdigest()
        if blob != git("rev-parse", f"{SOURCE}:{path}").decode().strip():
            raise ValueError("blob identity mismatch")
        dest = project / path.removeprefix("app/")
        dest.parent.mkdir(parents=True, exist_ok=True)
        dest.write_bytes(data)
        manifest[path] = {"git_blob": blob, "bytes": len(data), "sha256": hashlib.sha256(data).hexdigest()}
        if path.endswith((".gd", ".gdshader", ".gdshaderinc")):
            text = data.decode()
            queue.extend("app/" + x for x in re.findall(r'''preload\(\s*["']res://([^"']+)["']\s*\)''', text))
            queue.extend("app/" + x for x in re.findall(r'''#include\s+"res://([^"]+)"''', text))
    for filename in ["field.json", "scenery.json", "verify.gd"]:
        shutil.copyfile(HERE / filename, project / filename)
    (project / "project.godot").write_text('''config_version=5
[application]
config/name="OpenRC tree offset diagnostic"
config/features=PackedStringArray("4.8", "GL Compatibility")
[rendering]
renderer/rendering_method="gl_compatibility"
''')
    (out / "inputs.json").write_text(json.dumps({"source_commit": SOURCE,
        "scope": "Original public validators and collision construction in an isolated headless component project",
        "files": manifest, "fixture_files": {p.name: hashlib.sha256(p.read_bytes()).hexdigest()
            for p in [HERE / "field.json", HERE / "scenery.json", HERE / "verify.gd"]}}, indent=2) + "\n")
    print(json.dumps({"files": len(manifest), "bytes": sum(x["bytes"] for x in manifest.values()), "out": str(out)}))


if __name__ == "__main__":
    main()
