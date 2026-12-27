"""BG-04. Sample rigid film and airframe clearance on the shipped Gasser rigs.

Run in Blender 5.2.2 with -b --factory-startup --python-exit-code 1 --python
research/big-gasser/check_clearance.py. This does not test pushrods or flex.
"""
import json
import math
from pathlib import Path

import bpy
from mathutils import Matrix
from mathutils.bvhtree import BVHTree

ROOT = Path(__file__).resolve().parents[2]
FAMILY = ROOT / "app/assets/aircraft/big-gasser-123"


def triangles(objects):
    vertices, faces = [], []
    for obj in objects:
        offset = len(vertices)
        vertices.extend(obj.matrix_world @ v.co for v in obj.data.vertices)
        faces.extend(tuple(offset + i for i in tri.vertices) for tri in obj.data.loop_triangles)
    if not faces:
        raise ValueError("empty clearance target")
    return vertices, faces


def tree(mesh, pivot=None, degrees=0):
    vertices, faces = mesh
    if degrees:
        frame = pivot.matrix_world
        rotation = frame @ Matrix.Rotation(math.radians(degrees), 4, "X") @ frame.inverted()
        vertices = [rotation @ v for v in vertices]
    return BVHTree.FromPolygons(vertices, faces, all_triangles=True)


def sweep(path, stops):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(path))
    parts = ("aileron_left", "aileron_right", "elevator", "rudder")
    hinges = {name: bpy.data.objects[name + "_hinge"] for name in parts}
    moving = {name: {obj for obj in hinge.children_recursive if obj.type == "MESH"}
              for name, hinge in hinges.items()}
    fixed = {obj for obj in bpy.data.objects if obj.type == "MESH"
             and obj.name.startswith(("Extra300_root", "Film_Ala"))}
    body = tree(triangles(fixed.difference(*moving.values())))
    tail = {}
    for name in parts:
        mesh = triangles(moving[name])
        limit = stops[name.split("_")[0]]
        extent = max(math.ceil(limit), 38 if name.startswith("aileron") else 45 if name == "rudder" else 50)
        samples = {}
        for angle in sorted(set(range(-extent, extent + 1)) | {-limit, limit}):
            surface = tree(mesh, hinges[name], angle)
            if abs(angle) <= (extent if name.startswith("aileron") else limit) and surface.overlap(body):
                raise ValueError(f"{path.name} {name} hits airframe at {angle} deg")
            if name in ("elevator", "rudder"):
                samples[angle] = surface
        if samples:
            tail[name] = samples
    hits = [(e, r) for e, elevator in tail["elevator"].items()
            for r, rudder in tail["rudder"].items() if elevator.overlap(rudder)]
    for e, r in hits:
        if abs(e) <= stops["elevator"] and abs(r) <= stops["rudder"]:
            raise ValueError(f"{path.name} tail contact at elevator {e}, rudder {r} deg")
    # Positive control from the donor audit. Revisit after any change to the tail geometry.
    if (0, 40) not in hits:
        raise ValueError(f"{path.name} expected contact at neutral elevator and 40 deg rudder")
    print(path.name, "sampled stops clear, first tail contact at |rudder|", min(abs(r) for e, r in hits))


if __name__ == "__main__":
    data = json.loads((ROOT / "app/data/aircraft/big_gasser_123.json").read_bytes())
    stops = {key: q["value"] for key, q in data["controls"]["max_throw"].items()}
    rigs = sorted(FAMILY.glob("*.glb"))
    if len(rigs) != 4:
        raise ValueError("expected all four Gasser finishes")
    for rig in rigs:
        sweep(rig, stops)
