"""Prepare a local inspection GLB from the immutable guaro3d OBJ sample.

Run with the project's Blender 5.2.2, using a private profile and scratch drive:
blender --background --factory-startup --python research/guaro3d-twin-porter/build_visual.py -- \
    --source ORIGINAL.obj --out NEW_DIRECTORY

This is a reduced, static inspection candidate, not a stock aircraft or a flight
configuration. The missing MTL is replaced by an explicitly neutral inspection
material. Public redistribution of the source/derivative remains unresolved.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import math
import struct
import sys
from pathlib import Path

SOURCE_SHA256 = "d4834593e89a067e459ec12b512456618d99a2aa576e61f5214853ed564b5135"
SOURCE_SPAN = 339.224412
TARGET_SPAN_M = 1.6
DECIMATION_RATIO = 0.12
MAX_TRIANGLES = 200000
MAX_BYTES = 32 * 1024 * 1024
BOUND_TOLERANCE_M = 0.002


def bounds(objects):
    from mathutils import Vector
    points = [o.matrix_world @ Vector(c) for o in objects for c in o.bound_box]
    return {"min": [min(p[i] for p in points) for i in range(3)],
            "max": [max(p[i] for p in points) for i in range(3)]}


def triangles(objects):
    return sum(len(p.vertices) - 2 for o in objects for p in o.data.polygons)


def main():
    import bpy
    from mathutils import Matrix

    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", type=Path, required=True)
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("--deduplicate-overlap", action="store_true",
                        help="Remove exact duplicate Body673/Body1:15 faces before game reduction")
    args = parser.parse_args(sys.argv[sys.argv.index("--") + 1:])
    if bpy.app.version != (5, 2, 2):
        raise SystemExit("Use the project's verified Blender 5.2.2")
    source = args.source.resolve(strict=True)
    source_sha = hashlib.sha256(source.read_bytes()).hexdigest()
    if source_sha != SOURCE_SHA256:
        raise SystemExit("Source identity changed; inspect and review this revision first")
    output = args.out.resolve()
    if output.exists():
        raise SystemExit("Use a new output directory; existing evidence is preserved")
    if source.is_relative_to(output):
        raise SystemExit("The output directory must not contain the original source")
    output.mkdir(parents=True)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.wm.obj_import(filepath=str(source), forward_axis="NEGATIVE_Z", up_axis="Y",
                          use_split_objects=True, use_split_groups=True)
    objects = sorted((o for o in bpy.context.scene.objects if o.type == "MESH"), key=lambda o: o.name)
    if len(objects) != 40:
        raise SystemExit(f"Expected the inspected 40 source groups, got {len(objects)}")
    imported_triangles = triangles(objects)
    removed_overlap = 0
    if args.deduplicate_overlap:
        import bmesh
        by_name = {o.name: o for o in objects}
        reference, overlap = by_name["Body1:15"], by_name["Body673"]
        def key(obj, polygon):
            return tuple(sorted(tuple(obj.matrix_world @ obj.data.vertices[i].co) for i in polygon.vertices))
        existing = {key(reference, p) for p in reference.data.polygons}
        indices = {p.index for p in overlap.data.polygons if key(overlap, p) in existing}
        if len(indices) < 74000:
            raise SystemExit("Expected inspected exact overlap was not found")
        bm = bmesh.new()
        bm.from_mesh(overlap.data)
        bm.faces.ensure_lookup_table()
        bmesh.ops.delete(bm, geom=[bm.faces[i] for i in indices], context="FACES")
        bm.to_mesh(overlap.data)
        bm.free()
        removed_overlap = len(indices)
    # Raw OBJ coordinates: x lateral, y up, z toward the nose. Preserve handedness:
    # Blender's OBJ conversion gives (x,-z,y); turn 180 degrees about Blender Z.
    # glTF Y-up then gives (-source.x,source.y,-source.z), metres, nose -Z.
    scale = TARGET_SPAN_M / SOURCE_SPAN
    transform = Matrix.Rotation(math.pi, 4, "Z") @ Matrix.Scale(scale, 4)
    for o in objects:
        o.matrix_world = transform @ o.matrix_world
    bpy.context.view_layer.update()
    original_bounds = bounds(objects)
    material = bpy.data.materials.new("inspection_neutral_missing_MTL")
    material.diffuse_color = (0.6, 0.65, 0.7, 1)
    material.use_nodes = True
    shader = material.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Base Color"].default_value = (0.6, 0.65, 0.7, 1)
    shader.inputs["Roughness"].default_value = 0.55
    root = bpy.data.objects.new("airplane", None)
    bpy.context.scene.collection.objects.link(root)
    source_groups = []
    for index, o in enumerate(objects):
        name = o.name
        before = triangles([o])
        # Bake the coordinate conversion once; no reflection or non-unit object scale.
        o.data.transform(o.matrix_world)
        o.matrix_world = Matrix.Identity(4)
        o.data.materials.clear()
        o.data.materials.append(material)
        o["source_group"] = name
        o["inspection_only"] = True
        o.name = f"source_part_{index:02d}"
        bpy.context.view_layer.objects.active = o
        modifier = o.modifiers.new("inspection_reduction", "DECIMATE")
        modifier.ratio = DECIMATION_RATIO
        modifier.use_collapse_triangulate = True
        bpy.ops.object.modifier_apply(modifier=modifier.name)
        o.parent = root
        source_groups.append({"node": o.name, "source_group": name,
                              "before_triangles": before, "after_triangles": triangles([o])})
    bpy.context.view_layer.update()
    reduced_bounds = bounds(objects)
    bound_error = max(abs(reduced_bounds[k][i] - original_bounds[k][i])
                      for k in ("min", "max") for i in range(3))
    count = triangles(objects)
    if count > MAX_TRIANGLES or bound_error > BOUND_TOLERANCE_M:
        raise SystemExit(f"Inspection budget refused: triangles={count}, bound error={bound_error}")
    bpy.ops.object.select_all(action="DESELECT")
    root.select_set(True)
    for o in objects:
        o.select_set(True)
    glb = output / "guaro3d-twin-porter-inspection.glb"
    bpy.ops.export_scene.gltf(filepath=str(glb), export_format="GLB", use_selection=True,
        export_yup=True, export_apply=False, export_animations=False, export_cameras=False,
        export_lights=False, export_extras=True)
    data = glb.read_bytes()
    if len(data) > MAX_BYTES:
        raise SystemExit("Inspection GLB exceeds the existing Creator source-size budget")
    # The exporter can omit degenerate triangles. Count the actual instantiated
    # GLB index buffers independently of the pre-export Blender polygon count.
    chunk_bytes = struct.unpack_from("<I", data, 12)[0]
    document = json.loads(data[20:20 + chunk_bytes])
    exported_triangles = 0
    for node in document["nodes"]:
        if "mesh" in node:
            for primitive in document["meshes"][node["mesh"]]["primitives"]:
                if primitive.get("mode", 4) != 4:
                    raise SystemExit("Expected triangle-only inspection GLB")
                index_count = document["accessors"][primitive["indices"]]["count"]
                if index_count % 3:
                    raise SystemExit("Invalid exported triangle index count")
                exported_triangles += index_count // 3
    report = {"status": "static_inspection_candidate_not_flight_admitted",
        "source_sha256": source_sha, "blender": bpy.app.version_string,
        "blender_build_hash": bpy.app.build_hash.decode(), "source_triangles": 1284042,
        "imported_triangles": imported_triangles, "reduced_triangles": count,
        "exported_triangles": exported_triangles,
        "exact_overlap_faces_removed": removed_overlap,
        "source_to_gltf": "(-x, y, -z) * scale; source units unspecified",
        "scale_m_per_source_unit": scale, "target_span_m": TARGET_SPAN_M,
        "origin": "scaled source origin; physical wing-leading-edge datum unresolved",
        "bounds_blender_before": original_bounds, "bounds_blender_after": reduced_bounds,
        "maximum_bound_change_m": bound_error, "bound_tolerance_m": BOUND_TOLERANCE_M,
        "missing_material_library": "PC-6 Twin Porter 1 48.mtl",
        "material": "neutral inspection fallback; not an authored livery",
        "reduction": "per-source-group Blender Decimate COLLAPSE, ratio 0.12",
        "geometry_limits": "bound check only; local surface deviations not qualified",
        "source_groups": source_groups, "glb_bytes": len(data),
        "glb_sha256": hashlib.sha256(data).hexdigest()}
    (output / "build-report.json").write_text(json.dumps(report, indent=2) + "\n", encoding="utf8")
    print(json.dumps({k: report[k] for k in ("status", "imported_triangles", "reduced_triangles", "exported_triangles",
        "maximum_bound_change_m", "glb_bytes", "glb_sha256")}))
    print("TWIN_PORTER_INSPECTION_GLB_COMPLETE")


if __name__ == "__main__":
    main()
