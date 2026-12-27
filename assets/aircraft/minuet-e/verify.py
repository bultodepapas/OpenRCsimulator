"""Check the packed Blender rig, then import and exercise its static GLB."""

import json
import sys
from math import degrees, radians
from pathlib import Path

import bmesh
import bpy
from mathutils import Vector
from mathutils.bvhtree import BVHTree

dest = Path(sys.argv[sys.argv.index("--") + 1]).resolve()


def check_mounts(rig):
    # A disconnected component can also mean a buried part. Check physical surface
    # contact from each of the three independent assemblies at the neutral pose.
    rig.frame_set(48)
    shells = {}
    for o in rig.objects:
        if o.type == "MESH":
            points = [o.matrix_world @ v.co for v in o.data.vertices]
            shells[o.name] = BVHTree.FromPolygons(
                points, [p.vertices[:] for p in o.data.polygons]
            )
    sizes = {}
    for anchor in ("Monocoque", "Motor shaft", "Low pressure tyre"):
        assert anchor in shells, f"{anchor} touches a different assembly"
        pending = [shells.pop(anchor)]
        count = 0
        while pending:
            part = pending.pop()
            count += 1
            for name in list(shells):
                if part.overlap(shells[name]):
                    pending.append(shells.pop(name))
        sizes[anchor] = count
    assert not shells, sorted(shells)
    print("MINUET ASSEMBLIES", sizes)
    return sizes


def check_rig():
    bpy.ops.wm.open_mainfile(filepath=str(dest / "Minuet-42.blend"))
    rig = bpy.context.scene
    packed = [i for i in bpy.data.images if i.source == "FILE"]
    assert len(packed) == 8 and all(i.packed_file for i in packed)
    hub = rig.objects["propeller"]
    for name, holes in [
        ("Spinner", 1),
        ("Spoiler blade left", 8),
        ("Spoiler blade right", 8),
        ("Plywood ribs left", None),
        ("Plywood ribs right", None),
    ]:
        solid = bmesh.new()
        solid.from_mesh(rig.objects[name].data)
        if holes is not None:
            # Euler characteristic of each connected shell with through-bores.
            assert (
                len(solid.verts) - len(solid.edges) + len(solid.faces) == 2 - 2 * holes
            ), name
        assert all(e.is_manifold for e in solid.edges)
        assert solid.calc_volume(signed=True) > 0
        solid.free()
    sizes = check_mounts(rig)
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
        canopy = degrees(rig.objects["canopy_hinge"].rotation_euler.x)
        if frame <= 180 or frame == 240:
            assert abs(canopy) < 0.001
        if frame == 211:
            assert abs(canopy + 66) < 0.001
        if frame == 92:
            assert abs(spin - 720) < 0.001
        if frame == 163:
            assert (
                abs(degrees(rig.objects["rudder_hinge"].rotation_euler.x) - 18) < 0.001
            )
        for side in (
            "left",
            "right",
            "rudder",
            "elevator",
            "servo_rudder",
            "servo_elevator",
        ):
            socket = rig.objects["pushrod_socket_" + side]
            link = rig.objects["Pushrod " + side]
            assert link.parent == socket
            ball = rig.objects["ball_" + side].matrix_world.translation
            tip = (
                sum(
                    (link.matrix_world @ v.co for v in list(link.data.vertices)[16:]),
                    Vector(),
                )
                / 16
            )
            assert (tip - ball).length < 0.00001
        previous = spin
    print("MINUET RIG PASS", rig.frame_end, "frames,", len(packed), "packed maps")
    return sizes


assemblies = check_rig()
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=str(dest / "Minuet-42.glb"))
scene = bpy.context.scene
objects = scene.objects
meshes = [o for o in objects if o.type == "MESH"]


def verts(o):
    return [o.matrix_world @ v.co for v in o.data.vertices]


def tree(o):
    return BVHTree.FromPolygons(verts(o), [p.vertices[:] for p in o.data.polygons])


def check_wings(hits):
    # Exclude closure faces on the artificial panel splits. Spanwise beams go
    # through those end caps, but must stay inside the top and bottom covering.
    for side, sign in (("left", -1), ("right", 1)):
        skins = []
        for prefix in ("Inner_", "Outer_", "Tip_"):
            shell = objects[prefix + side]
            coords = verts(shell)
            faces = [
                p.vertices[:] for p in shell.data.polygons if abs(p.normal.x) < 0.99999
            ]
            skins.append(BVHTree.FromPolygons(coords, faces))
        for part in meshes:
            if part.get("section_id") != "11":
                continue
            coords = verts(part)
            if coords[0].x * sign < 0:
                continue
            frame = tree(part)
            for cover in skins:
                if frame.overlap(cover):
                    hits.add(("covering", part.name))
            if part.name.startswith("Wing servo "):
                assert not frame.overlap(tree(objects["Plywood ribs " + side]))


def check_canopy(hits):
    hinge = objects["canopy_hinge"]
    hinge.rotation_mode = "XYZ"
    assert (
        objects["Windshield"].parent == hinge and objects["Rear light"].parent != hinge
    )
    fixed = {
        o.name: tree(o)
        for o in meshes
        if o.get("section_id") == "41"
        or (o.parent != hinge and o.name.startswith("Canopy arch"))
        or o.name.startswith(
            (
                "Inner_",
                "Shoulder",
                "Root fillet",
                "Motor cowling",
                "Spinner",
                "Rear light",
            )
        )
    }
    moving = [
        o
        for o in hinge.children
        if o.type == "MESH" and not o.name.startswith("Canopy pin")
    ]
    for angle in range(67):
        hinge.rotation_euler.x = radians(-angle)
        bpy.context.view_layer.update()
        for o in moving:
            surface = tree(o)
            for name, shell in fixed.items():
                if shell.overlap(surface):
                    hits.add((name, o.name))
    hinge.rotation_euler.x = 0
    bpy.context.view_layer.update()


def motor_gap():
    # The inner chord on each flat magnet is closer to the axis than either vertex.
    copper_and_iron = [
        v
        for o in meshes
        if o.name.startswith(("Enamel coil", "Stator tooth"))
        for v in verts(o)
    ]
    stator = max(Vector((v.x, v.z)).length for v in copper_and_iron)
    inner = min(
        tree(o).find_nearest(Vector((0, -0.108, 0)))[3]
        for o in meshes
        if o.name.startswith("Rotor magnet")
    )
    assert inner > stator
    return round((inner - stator) * 1000, 3)


def check_fit(hits):
    # A bearing must permit relative rotation. Keep each moving subassembly
    # separate from the adjacent stationary parts through a full revolution.
    wheel = objects["wheel_hinge"]
    wheel.rotation_mode = "XYZ"
    fixed = {
        o.name: tree(o)
        for o in meshes
        if o.name == "Monocoque"
        or o.name.startswith(
            ("Fork cheek", "Wheel arch", "Wheel spindle", "Thrust ring", "Arch rivet")
        )
    }
    for angle in range(0, 360, 15):
        wheel.rotation_euler.x = radians(angle)
        bpy.context.view_layer.update()
        for part in wheel.children:
            moving = tree(part)
            for name, surface in fixed.items():
                if moving.overlap(surface):
                    hits.add((part.name, name))
    wheel.rotation_euler.x = 0
    bpy.context.view_layer.update()
    belly = fixed["Monocoque"]
    for o in meshes:
        if o.name.startswith(
            (
                "Ply former",
                "Spruce longeron",
                "Diagonal brace",
                "Radio bearer",
                "Flight pack",
                "Battery sled",
                "Cable bridge",
            )
        ) and tree(o).overlap(belly):
            hits.add((o.name, "Monocoque"))
        if o.name.startswith(("Root fillet", "Inner_")):
            surface = tree(o)
            for part in meshes:
                if part.name.startswith(
                    ("Seat", "Backrest", "Head rest", "Rear light", "Cockpit sill")
                ) and surface.overlap(tree(part)):
                    hits.add((o.name, part.name))
    for a, b in [("Flight pack", "Control column"), ("Motor shaft", "Motor cowling")]:
        if tree(objects[a]).overlap(tree(objects[b])):
            hits.add((a, b))
    for a, b in [
        ("Fin crown", "Keel"),
        ("Ear_left", "Stabilizer_left"),
        ("Ear_right", "Stabilizer_right"),
        ("Low pressure tyre", "Wheel rim"),
    ]:
        assert tree(objects[a]).overlap(tree(objects[b])), (a, b)
    return (
        min(belly.find_nearest(pt)[3] for pt in verts(objects["Low pressure tyre"]))
        * 1000
    )


def test():
    assert objects["propeller"].parent == objects["airplane"]
    assert objects["airplane"]["Blade fold"] == 0, (
        "GLB extras should agree with the neutral pose"
    )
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
            ("Spinner stud", "Louvre", "Cooling inlet", "Cowl screw", "Circumferential")
        )
    ]
    obstacles = {name: tree(objects[name]) for name in fixed}
    hits = set()
    assert all(o.matrix_world.determinant() > 0 for o in meshes)
    tire_gap = check_fit(hits)
    check_wings(hits)
    check_canopy(hits)
    print("WING AND CANOPY", sorted(hits), flush=True)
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
        "airbrake_left_hinge": (65, "Spoiler blade left", ["Inner_left"]),
        "airbrake_right_hinge": (65, "Spoiler blade right", ["Inner_right"]),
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
        moving_parts = [objects[part]]
        assert objects[part].parent == pivot
        if name.startswith("aileron"):
            moving_parts = [o for o in pivot.children if o.type == "MESH"]
        if name.startswith("airbrake"):
            moving_parts = [
                o
                for o in pivot.children
                if o.type == "MESH" and not o.name.startswith("Brake knuckle")
            ]
            side = name.split("_")[1]
            others.extend(["Spoiler recess " + side, "Spoiler bed " + side])
        shells = [(n, tree(objects[n])) for n in others]
        for i in range(-10, 1 if name.startswith("airbrake") else 11):
            pivot.rotation_euler.x = start + radians(i * angle / 10)
            bpy.context.view_layer.update()
            for movable in moving_parts:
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
        "connected_mesh_counts": assemblies,
        "tyre_vertex_distance_to_belly_mm": round(tire_gap, 3),
        "wheel_sweep_samples": 24,
        "pushrods_checked_per_frame": 6,
        "meshes": len(meshes),
        "triangles": sum(len(o.data.loop_triangles) for o in meshes),
        "folded_vertex_distance_to_cowl_mm": clearances,
        "rotor_radial_margin_mm": motor_gap(),
        "canopy_sweep_degrees": [0, 66],
        "overlaps": sorted(hits),
    }
    (dest / "inspection.json").write_text(json.dumps(report, indent=2) + "\n")
    assert not hits
    print("MINUET GLB PASS", report)


test()
