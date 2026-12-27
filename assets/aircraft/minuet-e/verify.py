"""Check the packed Blender rig, then import and exercise its static GLB."""

import json
import sys
from math import degrees, radians
from pathlib import Path

import bpy
from mathutils import Vector
from mathutils.bvhtree import BVHTree

dest = Path(sys.argv[sys.argv.index("--") + 1]).resolve()


def check_rig():
    bpy.ops.wm.open_mainfile(filepath=str(dest / "Minuet-42.blend"))
    rig = bpy.context.scene
    packed = [i for i in bpy.data.images if i.source == "FILE"]
    assert len(packed) == 6 and all(i.packed_file for i in packed)
    hub = rig.objects["propeller"]
    previous = 0
    for frame in range(1, rig.frame_end + 1):
        rig.frame_set(frame)
        spin = degrees(hub.rotation_euler.y)
        left = degrees(rig.objects["blade_left_hinge"].rotation_euler.z)
        right = degrees(rig.objects["blade_right_hinge"].rotation_euler.z)
        assert abs(left + right) < 0.001 and -0.001 <= left <= 79.001
        assert abs(spin - previous) < 0.001 or abs(left) < 0.001
        if frame in (1, 134, 163):
            assert abs(left - 79) < 0.001
        if frame == 92:
            assert abs(spin - 720) < 0.001
        if frame == 163:
            assert (
                abs(degrees(rig.objects["rudder_hinge"].rotation_euler.x) - 18) < 0.001
            )
            for side in ("left", "right"):
                socket = rig.objects["pushrod_socket_" + side]
                link = socket.children[0]
                ball = rig.objects["ball_" + side].matrix_world.translation
                tip = (
                    sum(
                        (
                            link.matrix_world @ v.co
                            for v in list(link.data.vertices)[16:]
                        ),
                        Vector(),
                    )
                    / 16
                )
                assert (tip - ball).length < 0.00001
        previous = spin
    print("MINUET RIG PASS", rig.frame_end, "frames,", len(packed), "packed maps")


check_rig()
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=str(dest / "Minuet-42.glb"))
scene = bpy.context.scene
objects = scene.objects
meshes = [o for o in objects if o.type == "MESH"]


def verts(o):
    return [o.matrix_world @ v.co for v in o.data.vertices]


def tree(o):
    return BVHTree.FromPolygons(verts(o), [p.vertices[:] for p in o.data.polygons])


def test():
    assert objects["propeller"].parent == objects["airplane"]
    points = [v for o in meshes for v in verts(o)]
    extents = [
        round(1000 * (max(p[k] for p in points) - min(p[k] for p in points)), 3)
        for k in range(3)
    ]
    print("Extents", extents)
    assert abs(extents[0] - 4200) < 0.1
    fixed = ["Motor cowling", "Monocoque", "Spinner", "Spinner backplate"]
    fixed += [
        o.name
        for o in meshes
        if o.name.startswith(
            ("Louvre", "Cooling inlet", "Cowl screw", "Circumferential")
        )
    ]
    obstacles = {name: tree(objects[name]) for name in fixed}
    hits = set()
    clearances = {}
    for side, sign in [("left", -1), ("right", 1)]:
        blade = objects["Carbon blade " + side]
        hinge = objects["blade_" + side + "_hinge"]
        assert blade.parent == hinge and hinge.parent == objects["propeller"]
        assert abs(max(abs(p.x) for p in verts(blade)) - 0.197) < 0.0001
        assert (
            hinge.matrix_world.translation - Vector((sign * 0.038, -0.040, 0))
        ).length < 1e-6
        parts = [o for o in hinge.children if o.type == "MESH"]
        minimum = 1e6
        for deg in range(80):
            hinge.rotation_mode = "XYZ"
            hinge.rotation_euler.z = radians(-sign * deg)
            bpy.context.view_layer.update()
            for part in parts:
                moving = tree(part)
                for name, obstacle in obstacles.items():
                    if moving.overlap(obstacle):
                        hits.add((name, part.name))
            if deg == 79:
                minimum = min(
                    obstacles["Motor cowling"].find_nearest(p)[3] for p in verts(blade)
                )
        clearances[side] = round(minimum * 1000, 3)
        hinge.rotation_euler.z = 0
    bpy.context.view_layer.update()
    # Check the moving skin against fixed neighbours. Knuckles are part of the bearings.
    targets = {
        "rudder_hinge": (25, "Rudder", ["Keel", "Fin crown", "Monocoque"]),
        "airbrake_left_hinge": (65, "Spoiler blade", ["Inner_left"]),
        "airbrake_right_hinge": (65, "Spoiler blade", ["Inner_right"]),
    }
    for side in ("left", "right"):
        targets["aileron_" + side + "_hinge"] = (
            18,
            "aileron_" + side,
            [n + side for n in ("Inner_", "Outer_", "Tip_")],
        )
        targets["elevator_" + side + "_hinge"] = (
            17,
            "Elevator_" + side,
            ["Keel", "Monocoque", "Stabilizer_" + side, "Ear_" + side],
        )
    for name, (angle, part, others) in targets.items():
        pivot = objects[name]
        pivot.rotation_mode = "XYZ"
        start = pivot.rotation_euler.x
        movable = next(o for o in pivot.children if o.name.startswith(part))
        shells = [(n, tree(objects[n])) for n in others]
        for i in range(-10, 1 if name.startswith("airbrake") else 11):
            pivot.rotation_euler.x = start + radians(i * angle / 10)
            bpy.context.view_layer.update()
            moving = tree(movable)
            for n, shell in shells:
                if moving.overlap(shell):
                    hits.add((n, movable.name))
        pivot.rotation_euler.x = start
        bpy.context.view_layer.update()
    print("Blade vertex to cowling, folded (mm)", clearances)
    print("Overlap pairs", sorted(hits))
    for o in meshes:
        o.data.calc_loop_triangles()
    report = {
        "dimensions_mm": extents,
        "meshes": len(meshes),
        "triangles": sum(len(o.data.loop_triangles) for o in meshes),
        "folded_vertex_distance_to_cowl_mm": clearances,
        "overlaps": sorted(hits),
    }
    (dest / "inspection.json").write_text(json.dumps(report, indent=2) + "\n")
    assert not hits
    print("MINUET GLB PASS", report)


test()
