#!/usr/bin/env python3
"""AS-VF-00: build and inspect an isolated aircraft import project, without rendering.

Uses the project's pinned engine and checked runner. All generated assets, import
caches, logs and profiles live under a fresh --out directory outside app/.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[2]
HERE = Path(__file__).resolve().parent
DEFAULTS = {
    "corsair": "app/assets/aircraft/f4u-corsair-250/f4u_corsair.glb",
    "avanti": "app/assets/aircraft/avanti-s-a200/avanti_s.glb",
    "timber": "app/assets/aircraft/turbo-lumber-evolution/timber.glb",
    "moonrunner": "app/assets/aircraft/moonrunner-x99/moonrunner_x99.glb",
    "x8": "app/assets/aircraft/skywalker-x8/skywalker_x8.glb",
    "hx700": "app/assets/aircraft/hx-700/hx-700.glb",
    "hx700_articulated": "app/assets/aircraft/hx-700/articulated/hx-700.glb",
}


def digest(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--out", required=True, type=Path)
    parser.add_argument("--godot", required=True, type=Path)
    parser.add_argument("--only", nargs="+", choices=sorted(DEFAULTS), default=list(DEFAULTS))
    args = parser.parse_args()
    out = args.out.resolve()
    if out.exists() or out == ROOT / "app" or ROOT / "app" in out.parents:
        parser.error("--out must be fresh and outside app/")
    engine = args.godot.resolve()
    version = subprocess.check_output([str(engine), "--version"], text=True).strip()
    if version != "4.8.beta2.official.cafc17a19":
        parser.error("This dated probe requires the source-pinned Godot 4.8.beta2.official.cafc17a19")
    for name in args.only:
        source = ROOT / DEFAULTS[name]
        if not source.is_file() or source.stat().st_size == 0:
            parser.error(f"Missing source: {source}; materialize the pinned asset first")
    project = out / "project"
    models = project / "models"
    models.mkdir(parents=True)
    (out / "profile").mkdir()
    (project / "project.godot").write_text(
        'config_version=5\n[application]\nconfig/name="Aircraft Import Census"\n'
        '[rendering]\nrenderer/rendering_method="gl_compatibility"\n'
        'textures/vram_compression/import_etc2_astc=true\n', encoding="utf-8")
    shutil.copy2(HERE / "inspect_import.gd", project / "inspect_import.gd")
    cases = []
    inputs = []
    for name in args.only:
        source = ROOT / DEFAULTS[name]
        sidecar = Path(str(source) + ".import")
        params = sidecar.read_text(encoding="utf-8").split("[params]", 1)[1]
        variants = [(name, params)]
        if name == "corsair":
            variants += [
                ("corsair_no_lods", params.replace("meshes/generate_lods=true", "meshes/generate_lods=false")),
                ("corsair_allow_compression", params.replace("meshes/force_disable_compression=true", "meshes/force_disable_compression=false")),
                ("corsair_no_shadow_mesh", params.replace("meshes/create_shadow_meshes=true", "meshes/create_shadow_meshes=false")),
            ]
        for case_id, case_params in variants:
            destination = models / (case_id + ".glb")
            shutil.copy2(source, destination)
            import_file = Path(str(destination) + ".import")
            import_file.write_text('[remap]\nimporter="scene"\nimporter_version=1\ntype="PackedScene"\n[params]' + case_params, encoding="utf-8")
            cases.append({"id": case_id, "source": DEFAULTS[name], "route": "editor_import", "resource": "res://models/" + destination.name})
            inputs.append({"case": case_id, "source": DEFAULTS[name], "source_sha256": digest(source),
                           "source_sidecar_sha256": digest(sidecar), "probe_sidecar_sha256": digest(import_file)})
    if "corsair" in args.only:
        for route in ["runtime_default", "runtime_explicit_lods"]:
            cases.append({"id": "corsair_" + route, "source": DEFAULTS["corsair"], "route": route,
                          "resource": "res://models/corsair.glb"})
    manifest = {"schema": "openrc-aircraft-import-probe-v1", "source_commit": subprocess.check_output(
        ["git", "rev-parse", "HEAD"], cwd=ROOT, text=True).strip(), "engine_version": version,
        "engine_sha256": digest(engine), "probe_sha256": digest(HERE / "inspect_import.gd"),
        "runner_sha256": digest(Path(__file__)), "inputs": inputs, "cases": cases}
    manifest_path = out / "manifest.json"
    manifest_path.write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
    environment = os.environ.copy()
    environment["XDG_DATA_HOME"] = str(out / "profile")
    checked = [sys.executable, str(ROOT / "tools/godot/run_checked.py"), "--out-dir", str(out / "checks")]
    commands = [
        checked + ["--label", "asset-import", "--timeout", "600", "--", str(engine), "--headless", "--path", str(project), "--audio-driver", "Dummy", "--import"],
        checked + ["--label", "asset-census", "--timeout", "300", "--require-text", f"Aircraft import census: {len(cases)} cases, 0 failed", "--", str(engine), "--headless", "--path", str(project), "--audio-driver", "Dummy", "--script", "res://inspect_import.gd", "--", "--manifest=" + str(manifest_path), "--out=" + str(out / "import-census.json")],
    ]
    for command in commands:
        print("Running", command[command.index("--label") + 1], flush=True)
        result = subprocess.run(command, cwd=ROOT, env=environment)
        if result.returncode:
            return result.returncode
    files = [{"path": str(p.relative_to(project)), "bytes": p.stat().st_size, "sha256": digest(p)}
             for p in sorted((project / ".godot/imported").glob("*")) if p.is_file()]
    (out / "imported-files.json").write_text(json.dumps(files, indent=2) + "\n", encoding="utf-8")
    print("Headless import evidence:", out)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
