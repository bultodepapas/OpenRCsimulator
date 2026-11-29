#!/usr/bin/env python3
"""Validate independent raw/import counts and summarize this dated experiment.

The checks address attribution and measurement integrity, not game correctness.
Run after the raw inventory and isolated engine probe; output must be new.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import sys
from pathlib import Path


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--inventory", type=Path, required=True)
    parser.add_argument("--imports", type=Path, required=True)
    parser.add_argument("--manifest", type=Path, required=True)
    parser.add_argument("--out", type=Path, required=True)
    args = parser.parse_args()
    if args.out.exists():
        parser.error("--out must be new")
    try:
        inventory_bytes = args.inventory.read_bytes()
        imports_bytes = args.imports.read_bytes()
        manifest_bytes = args.manifest.read_bytes()
        inventory, imports, manifest = (json.loads(data) for data in (inventory_bytes, imports_bytes, manifest_bytes))
    except (OSError, ValueError) as exc:
        parser.error(f"cannot read evidence input: {exc}")

    def indexed(rows, key, label):
        if not isinstance(rows, list):
            parser.error(f"{label} must be a list")
        result = {}
        for row in rows:
            if not isinstance(row, dict) or not isinstance(row.get(key), str) or not row[key]:
                parser.error(f"{label} has a missing or invalid {key}")
            if row[key] in result:
                parser.error(f"duplicate {label} {key}: {row[key]}")
            result[row[key]] = row
        return result

    files = indexed(inventory.get("files"), "path", "inventory files")
    cases = indexed(imports.get("cases"), "case", "census cases")
    manifest_inputs = indexed(manifest.get("inputs"), "case", "manifest inputs")
    manifest_cases = indexed(manifest.get("cases"), "id", "manifest cases")
    expected_inputs = {"corsair", "corsair_no_lods", "corsair_allow_compression", "corsair_no_shadow_mesh",
                       "avanti", "timber", "moonrunner", "x8", "hx700", "hx700_articulated"}
    required_controls = {"corsair", "corsair_no_lods", "corsair_no_shadow_mesh", "corsair_allow_compression",
                         "corsair_runtime_default", "corsair_runtime_explicit_lods"}
    missing_controls = sorted(required_controls - cases.keys())
    if missing_controls:
        parser.error("missing required census cases: " + ", ".join(missing_controls))
    checks = []

    def check(name, passed, detail=None):
        record = {"check": name, "passed": bool(passed)}
        if not passed and detail:
            record["detail"] = detail
        checks.append(record)

    def valid_sha256(value):
        return isinstance(value, str) and len(value) == 64 and all(c in "0123456789abcdef" for c in value)

    check("raw inventory complete", inventory["complete"] and not inventory["errors"])
    check("import probe has no failures", not imports["failures"])
    check("same source baseline", inventory["source_commit"] == imports["source_commit"])
    check("headless scope explicit", imports["display_driver"] == "headless" and not imports["gpu_performance_measured"])
    check("import manifest schema", manifest.get("schema") == "openrc-aircraft-import-probe-v1")
    check("manifest source baseline matches when present", "source_commit" not in manifest or (
        manifest["source_commit"] == inventory["source_commit"] == imports["source_commit"]))
    check("manifest contains all ten expected imported inputs", set(manifest_inputs) == expected_inputs,
          f"expected {sorted(expected_inputs)}, got {sorted(manifest_inputs)}")
    check("census and manifest case rosters match", set(cases) == set(manifest_cases),
          f"census {sorted(cases)}, manifest {sorted(manifest_cases)}")
    check("manifest editor cases match input roster", set(manifest_inputs) == {
        name for name, item in manifest_cases.items() if item.get("route") == "editor_import"})
    for name, item in manifest_inputs.items():
        source = item.get("source")
        manifest_case = manifest_cases.get(name, {})
        raw_hash = files.get(source, {}).get("sha256")
        supplied_hash = item.get("source_sha256")
        check(name + " manifest input source matches editor case",
              manifest_case.get("route") == "editor_import" and source == manifest_case.get("source") and source in files,
              f"input source {source!r}, editor source {manifest_case.get('source')!r}")
        check(name + " raw/manifest GLB SHA256", valid_sha256(raw_hash) and raw_hash == supplied_hash,
              f"raw SHA256 {raw_hash!r}, manifest SHA256 {supplied_hash!r}")
    for name, case in cases.items():
        manifest_case = manifest_cases.get(name, {})
        source = case.get("source")
        check(name + " census/manifest case source and route", source is not None
              and source == manifest_case.get("source") and case.get("route") == manifest_case.get("route"),
              f"census source/route {source!r}/{case.get('route')!r}, manifest {manifest_case.get('source')!r}/{manifest_case.get('route')!r}")
        # Runtime routes reuse an editor resource: resolve it to an input, then to its raw hash.
        resource = manifest_case.get("resource")
        matching_inputs = [manifest_inputs.get(editor_name, {}) for editor_name, editor in manifest_cases.items()
                           if editor.get("route") == "editor_import" and editor.get("resource") == resource
                           and resource is not None and editor.get("source") == source]
        raw_hash = files.get(source, {}).get("sha256")
        check(name + " manifest resource resolves to hashed census source", bool(matching_inputs)
              and valid_sha256(raw_hash)
              and all(item.get("source") == source and item.get("source_sha256") == raw_hash for item in matching_inputs),
              f"source {source!r}, resource {resource!r}, matching editor inputs {len(matching_inputs)}")
        raw = files.get(source, {}).get("counts", {})
        measured = case["totals"]
        check(name + " raw/import triangles", raw.get("active_triangles_nominal") is not None and raw["active_triangles_nominal"] == measured["triangles"])
        check(name + " raw/import mesh instances", raw.get("active_mesh_instances") is not None and raw["active_mesh_instances"] == measured["mesh_instances"])
        check(name + " raw/import surfaces", raw.get("active_surfaces") is not None and raw["active_surfaces"] == measured["surfaces"])
        check(name + " stored LOD floor bounded", 0 < measured["minimum_lod_triangles"] <= measured["triangles"])
    base = cases["corsair"]["totals"]
    no_lods = cases["corsair_no_lods"]["totals"]
    no_shadow = cases["corsair_no_shadow_mesh"]["totals"]
    compressed = cases["corsair_allow_compression"]["totals"]
    runtime = cases["corsair_runtime_default"]["totals"]
    generated = cases["corsair_runtime_explicit_lods"]["totals"]
    check("existing independent Corsair preflight counts", (base["triangles"], base["mesh_instances"], base["surfaces"]) == (337664, 46, 57))
    check("editor LOD generation present", base["surfaces_with_lods"] == base["surfaces"])
    check("LOD negative control", no_lods["surfaces_with_lods"] == no_lods["unique_lod_index_bytes"] == 0)
    check("LOD retains vertex attributes", base["unique_vertex_attribute_skin_bytes"] == no_lods["unique_vertex_attribute_skin_bytes"])
    check("LOD extra bytes explained", base["unique_packed_geometry_bytes"] - no_lods["unique_packed_geometry_bytes"] == base["unique_lod_index_bytes"])
    check("shadow negative control", no_shadow["shadow_mesh_instances"] == no_shadow["unique_shadow_packed_bytes"] == 0)
    check("shadow control leaves main geometry", base["unique_packed_geometry_bytes"] == no_shadow["unique_packed_geometry_bytes"])
    check("runtime default lacks generated LOD", runtime["surfaces_with_lods"] == runtime["unique_lod_index_bytes"] == 0)
    check("explicit runtime native LOD generated", generated["surfaces_with_lods"] == generated["surfaces"] and generated["minimum_lod_triangles"] < generated["triangles"])
    corsairs = [row for path, row in files.items() if "/f4u-corsair-250/" in path]
    corsair_paths = {row["path"] for row in corsairs}
    shared = [entry for entry in inventory["cross_file_geometry_accessor_payloads"] if corsair_paths <= set(entry["files"])]
    texture_sets = {}
    for row in files.values():
        totals = {}
        for cap in ["original", "1024", "2048", "4096"]:
            # Deduplicate identical encoded image content within this file.
            seen = set()
            rgba = block = 0
            for image in row["images"]:
                if image["sha256"] in seen or image["mip_estimates"] is None:
                    continue
                seen.add(image["sha256"])
                rgba += image["mip_estimates"][cap]["rgba8_bytes"]
                block += image["mip_estimates"][cap]["block_4x4_16_bytes"]
            totals[cap] = {"hypothetical_rgba8_bytes": rgba, "hypothetical_4x4_16byte_block_bytes": block}
        texture_sets[row["path"]] = totals
    summary = {
        "schema": "openrc-aircraft-fidelity-summary-v1", "source_commit": imports["source_commit"],
        "input_sha256": {"inventory": hashlib.sha256(inventory_bytes).hexdigest(),
                         "imports": hashlib.sha256(imports_bytes).hexdigest(),
                         "manifest": hashlib.sha256(manifest_bytes).hexdigest(),
                         "summarizer": hashlib.sha256(Path(__file__).read_bytes()).hexdigest()},
        "checks": checks, "passed": all(item["passed"] for item in checks),
        "raw_glb_count": len(files), "raw_glb_total_bytes": sum(row["bytes"] for row in files.values()),
        "cases": [{"case": name, **case["totals"]} for name, case in cases.items()],
        "corsair": {"livery_files": len(corsairs), "raw_livery_bytes": sum(row["bytes"] for row in corsairs),
                    "common_accessor_content_groups": len(shared),
                    "common_accessor_logical_bytes": sum(item["logical_payload_bytes"] for item in shared),
                    "stored_minimum_lod_ratio": base["minimum_lod_triangles"] / base["triangles"],
                    "allow_compression_main_byte_saving": base["unique_packed_geometry_bytes"] - compressed["unique_packed_geometry_bytes"],
                    "allow_compression_main_saving_fraction": 1 - compressed["unique_packed_geometry_bytes"] / base["unique_packed_geometry_bytes"]},
        "texture_estimates_per_file": texture_sets,
        "scope": "Stored geometry and hypothetical image costs only; no drawn LOD, FPS, GPU residency, visual or target-hardware acceptance.",
    }
    with args.out.open("x", encoding="utf-8") as output:
        json.dump(summary, output, indent=2)
        output.write("\n")
    print(f"Evidence consistency: {sum(item['passed'] for item in checks)}/{len(checks)} checks passed")
    for item in checks:
        if not item["passed"]:
            print(f"FAILED: {item['check']}: {item.get('detail', 'evidence differs')}", file=sys.stderr)
    return 0 if summary["passed"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
