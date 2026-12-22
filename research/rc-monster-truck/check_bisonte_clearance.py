"""Blender check of the runtime pickup against the MT8 rig's tyre sweep."""

import json
from math import cos, hypot, radians, sin, sqrt, tau
from pathlib import Path

import bpy
from mathutils import Vector
from mathutils.bvhtree import BVHTree

BUNDLE = Path(__file__).resolve().parents[2] / "app/assets/vehicles/mt8-bisonte"
MARGIN = 0.001
SEGMENTS = 96


def tyre_envelope(wheel):
    # Include the extreme tread blocks at every roll angle. Circumscribe the
    # resulting cylinder so polygon chords cannot cut into the clearance margin.
    vertices = [wheel.matrix_world.to_3x3() @ v.co for v in wheel.data.vertices]
    radius = (max(hypot(p.y, p.z) for p in vertices) + MARGIN) / cos(tau / (2 * SEGMENTS))
    width = max(abs(p.x) for p in vertices) + MARGIN
    ring = [(radius * cos(i * tau / SEGMENTS), radius * sin(i * tau / SEGMENTS)) for i in range(SEGMENTS)]
    return [(x, y, z) for x in (-width, width) for y, z in ring]


def check():
    if not bpy.app.background:
        raise RuntimeError("Run in an isolated Blender background session")
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(BUNDLE / "MT8_Bisonte.glb"))
    spec = json.loads((BUNDLE / "mt8_spec.json").read_text(encoding="utf8"))
    body = bpy.data.objects["Body"]
    shell = BVHTree.FromPolygons(
        [body.matrix_world @ v.co for v in body.data.vertices],
        [list(face.vertices) for face in body.data.polygons],
    )
    n = SEGMENTS
    faces = [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)]
    faces.extend([list(range(n)), list(range(n, 2 * n))])
    steps = range(-round(1000 * spec["travel_droop"]), round(1000 * spec["travel_bump"]) + 1, 5)
    lock = round(spec["steer_max_deg"])
    length = spec["arm_length"]
    checked = 0
    for tag, corner in spec["corners"].items():
        tyre = tyre_envelope(bpy.data.objects[tag + "_WheelMesh"])
        x0, y0, z0 = corner["wheel_center_rest"]
        for mm in steps:
            # The parallel arms retract laterally on both bump and droop.
            travel = mm / 1000
            side = {"left": -1, "right": 1}[corner["side"]]
            x = x0 + side * (sqrt(length**2 - travel**2) - length)
            # Godot X/Y/Z becomes Blender X/-Z/Y.
            center = Vector((x, -z0, y0 + travel))
            for angle in range(-lock, lock + 1, 2) if corner["axle"] == "front" else (0,):
                c, s = cos(radians(angle)), sin(radians(angle))
                points = [center + Vector((c * u - s * v, s * u + c * v, w)) for u, v, w in tyre]
                if shell.overlap(BVHTree.FromPolygons(points, faces)):
                    raise ValueError(f"Shell intersects padded {tag} tyre at {mm} mm, {angle} degrees")
                checked += 1
    print(f"Bisonte shell clears {checked} sampled tyre poses with {MARGIN * 1000:g} mm padding")


if __name__ == "__main__":
    check()
