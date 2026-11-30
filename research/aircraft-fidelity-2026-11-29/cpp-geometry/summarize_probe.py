#!/usr/bin/env python3
"""Check and aggregate the retained Corsair CPU probe; no GPU inference."""
import argparse
import hashlib
import json
from pathlib import Path

SOURCE_SHA256 = "9fa3b86a9b33cdc16eefde328b347bb8af2c4191684f4c7db922acf7ba2c0851"


def summarize(path):
    raw = path.read_bytes()
    data = json.loads(raw)
    if data["declared_source_sha256"] != SOURCE_SHA256:
        raise ValueError("this summary is qualified only for the retained Corsair source")
    if data["meshoptimizer_version"] != "1.2" or data["probe_vertex_stride_bytes"] != 56:
        raise ValueError("unexpected probe version/layout")
    expected_checks = {
        "indices_in_range", "triangle_counts_valid",
        "ordered_and_compacted_triangle_tuples_and_vertex_bytes_preserved",
        "index_sequence_roundtrip_exact",
    }
    if set(data["checks"]) != expected_checks or any(value is not True for value in data["checks"].values()):
        raise ValueError("native invariant missing or failed")
    expected_settings = {
        "target_error": 0.01,
        "error_units": "relative to surface extents; attribute-aware error is combined, not Hausdorff",
        "normal_weights": [1, 1, 1], "uv0_weights": [10, 10],
        "lock_border": True, "prune": False, "permissive": False,
    }
    if data["simplification"] != expected_settings:
        raise ValueError("unexpected simplification settings")
    if any(data["analysis_model"].get(k) != v for k, v in {
            "cache_size": 16, "warp_size": 0, "primitive_group_size": 0}.items()):
        raise ValueError("unexpected CPU analyzer settings")
    surfaces = data["surfaces"]
    if len(surfaces) != 57 or len({(s["mesh"], s["primitive"]) for s in surfaces}) != 57:
        raise ValueError("unexpected or duplicate surfaces")
    triangles = sum(s["source_triangles"] for s in surfaces)
    vertices = sum(s["source_vertices"] for s in surfaces)
    # Fetch compaction removes unreferenced vertices. This is the appropriate
    # unique-referenced denominator, rather than averaging per-surface ratios.
    referenced_vertices = sum(s["ordered_compact_vertices"] for s in surfaces)
    if (triangles, vertices, referenced_vertices) != (337664, 266598, 266598):
        raise ValueError("unexpected source or referenced counts")
    if data["totals"]["source_triangles"] != triangles or data["totals"]["source_vertices"] != vertices:
        raise ValueError("native totals disagree")
    analyzers = {}
    for name in ("baseline", "ordered"):
        transformed = sum(s[name]["transformed"] for s in surfaces)
        fetched = sum(s[name]["fetched_bytes"] for s in surfaces)
        analyzers[name] = {
            "transformed_vertices_model": transformed,
            "fetched_bytes_model": fetched,
            "acmr": transformed / triangles,
            "atvr": transformed / referenced_vertices,
            "overfetch": fetched / (referenced_vertices * 56),
        }
    lods = {}
    for name in ("geometry_50", "normal_uv0_50", "geometry_10", "normal_uv0_10"):
        percent = int(name.rsplit("_", 1)[1])
        for surface in surfaces:
            item = surface[name]
            if item["target_triangles"] != max(1, surface["source_triangles"] * percent // 100):
                raise ValueError("target rounding mismatch")
            if not 0 <= item["actual_triangles"] <= surface["source_triangles"]:
                raise ValueError("invalid reduced triangle count")
            if not 0 <= item["compact_vertices"] <= surface["source_vertices"]:
                raise ValueError("invalid compact vertex count")
            if item["compact_probe_vertex_bytes"] != 56 * item["compact_vertices"]:
                raise ValueError("vertex byte model mismatch")
            if item["uint32_index_bytes"] != 12 * item["actual_triangles"]:
                raise ValueError("index byte model mismatch")
        fields = ("target_triangles", "actual_triangles", "compact_vertices",
                  "compact_probe_vertex_bytes", "uint32_index_bytes")
        lods[name] = {field: sum(s[name][field] for s in surfaces) for field in fields}
        lods[name]["surfaces_above_target"] = sum(
            s[name]["actual_triangles"] > s[name]["target_triangles"] for s in surfaces)
        lods[name]["fraction_of_source_triangles"] = lods[name]["actual_triangles"] / triangles
    encoded_bytes = sum(s["sequence_encoded_bytes"] for s in surfaces)
    if encoded_bytes != data["totals"]["sequence_encoded_bytes"]:
        raise ValueError("index sequence byte total mismatch")
    return {
        "schema": "openrc-cpp-geometry-probe-summary-v1",
        "raw_result_sha256": hashlib.sha256(raw).hexdigest(),
        "source_sha256": SOURCE_SHA256,
        "source": {"surfaces": len(surfaces), "triangles": triangles,
                   "vertices": vertices, "referenced_vertices": referenced_vertices},
        "analyzer_aggregate": analyzers,
        "simplification_aggregate": lods,
        "index_sequence_codec": {"input_uint32_bytes": triangles * 12,
                                 "encoded_bytes": encoded_bytes},
        "scope": "Raw GLB CPU software models and independent simplified index sets; not GPU performance, Godot LOD parity, or visual acceptance.",
    }


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("results", type=Path)
    args = parser.parse_args()
    print(json.dumps(summarize(args.results), indent=2))
