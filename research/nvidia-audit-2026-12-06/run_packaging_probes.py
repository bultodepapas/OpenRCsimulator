#!/usr/bin/env python3
"""Bounded offline witnesses for NVIDIA source-cache and product-preflight gaps.

All mutations are restricted to a new output directory. No engine, DLL or product
is built or executed. An observed counterexample is not repaired behavior.
"""
from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path
import subprocess
import sys
import zipfile

ROOT = Path(__file__).resolve().parents[2]
NATIVE = ROOT / "tools/graphics/native"
sys.path.insert(0, str(NATIVE))
import build
import product


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--out", type=Path, required=True)
    args = parser.parse_args()
    output = args.out.resolve()
    if output.exists() or output.is_relative_to((ROOT / "app").resolve()):
        parser.error("--out must be new and outside app/")
    output.mkdir(parents=True)
    archive = output / "source.zip"
    with zipfile.ZipFile(archive, "w") as package:
        package.writestr("source/untouched.cpp", "// pinned source\n")
        package.writestr("source/required.dll", b"pinned test bytes, not executable")
    spec = (archive.name, "https://invalid.example/not-used", build.sha256(archive), "source")
    extracted = build.fetch(output, spec)
    (extracted / "untouched.cpp").write_text("// changed after extraction\n", encoding="utf-8")
    (extracted / "required.dll").unlink()
    second = build.fetch(output, spec)
    extraction = {"archive_sha256_matches": build.sha256(archive) == spec[2],
                  "modified_source_retained": (second / "untouched.cpp").read_text(encoding="utf-8") == "// changed after extraction\n",
                  "deleted_archive_member_not_restored": not (second / "required.dll").exists(),
                  "scope": "actual fetch() against a synthetic local ZIP, no network or native build"}
    presets = {}
    for value in (None, "J", "K"):
        source = b'config_version=5\n[rendering]\nrenderer/rendering_method="gl_compatibility"\n'
        if value is not None:
            source += ('streamline/dlss_preset="' + value + '"\n').encode()
        result = product.snapshot_project(source)
        presets["absent" if value is None else value] = {
            "accepted": True, "forward_plus_selected": b'renderer/rendering_method="forward_plus"' in result,
            "scope": "snapshot_project() only; no claim that later current-source export succeeds"}
    ignored = {}
    for name in ("app/native/kernel/package-windows.json", "app/native/kernel/openrc_native_kernel.dll"):
        check = subprocess.run(["git", "check-ignore", "--no-index", name], cwd=ROOT, text=True, capture_output=True)
        ignored[name] = {"ignored": check.returncode == 0, "exit_code": check.returncode}
    base_proofs = set(product.external_proof_files(ROOT / "app"))
    overlay_missing = {}
    overlay_paths = sorted((ROOT / "app/data/aircraft_model_overlays").glob("*.json"))
    for manifest in overlay_paths:
        model = json.loads(manifest.read_text(encoding="utf-8"))
        records = [model["source_registry"], model["geometry"]["source"]]
        records.extend(model.get("authoring_sources", []))
        records.extend(model.get("dependencies", []))
        overlay_missing[manifest.name] = sorted({row["path"] for row in records
                                               if not row["path"].startswith("res://")
                                               and row["path"] not in base_proofs})
    receipt = {"format": "openrc-nvidia-audit-packaging-probe-v1",
               "source_commit": subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=ROOT, text=True).strip(),
               "sources_sha256": {str(path.relative_to(ROOT)): hashlib.sha256(path.read_bytes()).hexdigest()
                                  for path in (NATIVE / "build.py", NATIVE / "product.py", Path(__file__), *overlay_paths)},
               "extraction_cache": extraction, "preset_guard": presets,
               "native_kernel_ignored_paths": ignored,
               "overlay_proofs_omitted_from_snapshot_list": overlay_missing,
               "additional_snapshot_files": product.additional_snapshot_files()}
    (output / "receipt.json").write_text(json.dumps(receipt, indent=2, sort_keys=True) + "\n", encoding="utf-8")
    print(json.dumps(receipt, indent=2, sort_keys=True))
    return 0 if (all(extraction[key] for key in ("archive_sha256_matches", "modified_source_retained", "deleted_archive_member_not_restored"))
                 and all(row["ignored"] for row in ignored.values())
                 and sum(len(paths) for paths in overlay_missing.values()) == 7) else 1


if __name__ == "__main__":
    raise SystemExit(main())
