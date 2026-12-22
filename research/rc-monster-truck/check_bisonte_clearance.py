"""Blender checks for the Bisonte suspension and tyre sweep."""

import json
from math import asin, atan2, cos, hypot, radians, sin, sqrt, tau
from pathlib import Path

import bpy
from mathutils import Matrix, Vector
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


def mesh_tree(obj, matrix):
    return BVHTree.FromPolygons(
        [matrix @ v.co for v in obj.data.vertices], [list(p.vertices) for p in obj.data.polygons]
    )


def suspension(tag, corner, spec, travel, fixed):
    """Reconstruct the rig in Blender coordinates. Each spring may touch only its end planes."""
    objects = bpy.data.objects
    # The rig rotates around glTF +Z, which maps to Blender -Y.
    rot = Matrix.Rotation(-corner["arm_rotation_sign"] * asin(travel / spec["arm_length"]), 4, "Y")
    obstacles = dict(fixed)
    for name in ("ArmLower", "ArmUpper"):
        arm = objects[tag + "_" + name]
        obstacles[name] = mesh_tree(arm, arm.matrix_world @ rot)
    result = {}
    lower = objects[tag + "_ArmLower"].matrix_world @ rot
    for label in corner["shocks"]:
        prefix = tag + "_Shock" + label + "_"
        body, shaft, spring = [objects[prefix + n] for n in ("Body", "Shaft", "Spring")]
        top = body.matrix_world.translation
        bottom = lower @ shaft.location
        delta = bottom - top
        for position, limit in ((-spec["travel_droop"], "max"), (0, "rest"), (spec["travel_bump"], "min")):
            if travel == position and abs(delta.length - spec["shock_length"][limit]) > 1e-6:
                raise ValueError(f"{prefix}incorrect eye separation at {travel:g} m")
        axis = Matrix.Rotation(atan2(-delta.x, -delta.z), 4, "Y")
        span = delta.length - spec["shock_cap_up"] - spec["shock_cap_lo"]
        body_pose = Matrix.Translation(top) @ axis
        shaft_pose = Matrix.Translation(bottom) @ axis
        case = mesh_tree(body, body_pose)
        rod = mesh_tree(shaft, shaft_pose)
        if case.overlap(rod):
            raise ValueError(f"{prefix}body hits shaft or cup at {travel:g} m")
        # Allow 10 microns at either end for contact with the flat spring seats.
        gap = 1e-5
        if travel == 0:
            high = max(v.co.z for v in spring.data.vertices)
            low = min(v.co.z for v in spring.data.vertices)
            if abs(high) > gap or abs(low + span) > gap or abs(spring.location.z + spec["shock_cap_up"]) > gap:
                raise ValueError(f"{prefix}spring endpoints do not match the seats")
        shift = Matrix.Translation(spring.location - Vector((0, 0, gap)))
        scale = Matrix.Diagonal((1, 1, (span - 2 * gap) / spec["spring_rest_len"], 1))
        coil = mesh_tree(spring, body_pose @ shift @ scale)
        if coil.overlap(case) or coil.overlap(rod):
            raise ValueError(f"{prefix}spring fouls damper at {travel:g} m")
        for name, tree in (("Body", case), ("Shaft", rod), ("Spring", coil)):
            for other, test in obstacles.items():
                if tree.overlap(test):
                    raise ValueError(f"{prefix}{name} hits {other} at {travel:g} m")
            result[prefix + name] = tree
    return result


def check():
    if not bpy.app.background:
        raise RuntimeError("Run in an isolated Blender background session")
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(BUNDLE / "MT8_Bisonte.glb"))
    spec = json.loads((BUNDLE / "mt8_spec.json").read_text(encoding="utf8"))
    body = bpy.data.objects["Body"]
    chassis = bpy.data.objects["Chassis"]
    drive = bpy.data.objects["Propulsion"]
    bumpers = [bpy.data.objects[name] for name in ("Bumper_F", "Bumper_R")]
    fixed = {obj.name: mesh_tree(obj, obj.matrix_world) for obj in (body, chassis, drive, *bumpers)}
    if fixed["Propulsion"].overlap(fixed["Body"]):
        raise ValueError("Electric installation intersects pickup shell")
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
            shocks = suspension(tag, corner, spec, travel, fixed)
            for angle in range(-lock, lock + 1, 2) if corner["axle"] == "front" else (0,):
                c, s = cos(radians(angle)), sin(radians(angle))
                points = [center + Vector((c * u - s * v, s * u + c * v, w)) for u, v, w in tyre]
                envelope = BVHTree.FromPolygons(points, faces)
                for name, test in {**fixed, **shocks}.items():
                    if test.overlap(envelope):
                        raise ValueError(f"{name} intersects padded {tag} tyre at {mm} mm, {angle} degrees")
                checked += 1
    print(
        f"Bisonte shell, bumpers, chassis, electric installation and shocks clear {checked} sampled tyre poses with {MARGIN * 1000:g} mm padding"
    )


if __name__ == "__main__":
    check()
