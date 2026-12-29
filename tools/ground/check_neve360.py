"""Reopen and inspect the RCV-53 Trail assembly with Blender in background mode."""

import json
from math import atan2, hypot, pi
from pathlib import Path

import bpy
from mathutils import Vector
from mathutils.bvhtree import BVHTree

scene = bpy.context.scene
objects = scene.objects
directory = Path(bpy.data.filepath).parent
manifest = json.loads((directory / "assembly.json").read_text())
assert not bpy.data.libraries
assert (scene.frame_start, scene.frame_end) == (1, 97)
assert all(o.matrix_world.determinant() > 0 for o in objects)
assert all(name in objects for name in manifest["pivots_m"])
forbidden = (
    "Blade_",
    "Lift_",
    "Trip_edge",
    "Angle_servo",
    "Trunnion",
    "Rolled blade",
    "Cutting strip",
    "Coilover",
    "Shock tower",
    "Piston_",
    "Outer beam",
    "Hanger",
    "ESC heat sink",
)
assert not [o.name for o in objects if o.name.startswith(forbidden)]
assert "Nose_module" in objects
for prefix, count in [
    ("Shoe_", 104),
    ("Roller_", 8),
    ("Band_", 4),
    ("Anchor_", 4),
    ("Arm_", 4),
    ("Rocker_", 4),
    ("Torsion housing", 4),
    ("Drive dog", 48),
    ("Mini16_", 2),
    ("Fusion envelope", 2),
    ("Rotor shaft", 2),
    ("Face screw", 4),
    ("Power key", 2),
    ("AUX plug", 2),
    ("BEC insulated end", 1),
    ("EC2 branch", 2),
    ("PWM plug", 2),
]:
    assert sum(o.name.startswith(prefix) for o in objects) == count, prefix

meshes = [o for o in objects if o.type == "MESH" and o.name != "Plinth"]


def matching(*prefixes):
    found = [o for o in meshes if o.name.startswith(prefixes)]
    assert found, prefixes
    return found


def position(name):
    return objects[name].matrix_world.translation


def surface(o, epsilon=0):
    ev = o.evaluated_get(graph)
    mesh = ev.data
    matrix = ev.matrix_world
    return BVHTree.FromPolygons(
        [matrix @ v.co for v in mesh.vertices],
        [tuple(f.vertices) for f in mesh.polygons],
        epsilon=epsilon,
    )


def rest_connectivity():
    # Nominal skin contacts with a small tolerance for pins and sleeves.
    # This audit detects detached islands, not joint strength or fit class.
    trees = {o: surface(o, 0.000035) for o in meshes}
    todo = set(meshes)
    todo.remove(objects["Belly pan"])
    stack = [objects["Belly pan"]]
    while stack:
        tree = trees[stack.pop()]
        found = {o for o in todo if tree.overlap(trees[o])}
        stack.extend(found)
        todo -= found
    assert not todo, sorted(o.name for o in todo)[:25]
    print("Connected rest meshes at 0.035 mm BVH tolerance", len(trees), flush=True)


scene.frame_set(1)
graph = bpy.context.evaluated_depsgraph_get()
rest_connectivity()
# Test selected moving interfaces, leaving intentional rubber/roller and
# shaft/bearing contact out. Rebuild trees from evaluated shape keys.
gear_sets = [
    (objects[a + "_" + s], objects[b + "_" + s])
    for s in ("L", "R")
    for a, b in [("Pinion", "Intermediate"), ("Compound", "Final")]
]
checks = [([a], [b]) for a, b in gear_sets] + [
    (
        matching(
            "Pinion_",
            "Compound_",
            "Intermediate_",
            "Final_",
            "Machined rim",
            "Locking boss",
            "Compound collar",
            "Rotor shaft",
            "Spindle seat",
        ),
        matching(
            "Bearing_",
            "Face screw",
            "Belly pan",
            "Wear strip",
            "Keel",
            "Longeron",
            "Gear cradle",
            "Cassette",
            "Bottom guard",
            "Front guard",
            "Upper shield",
            "Guard bridge",
            "Splash cover",
            "Rail splice",
            "Front cab seat",
        ),
    ),
    (
        matching("Drive dog"),
        matching(
            "Cleat",
            "Guide horn",
            "Grip block",
            "Centre lug",
            "Pivot shaft",
            "Arm boss",
            "Forged arm",
        ),
    ),
    (
        matching(
            "Torsion housing",
            "End shield",
            "Elastomer",
            "Pivot shaft",
            "Reaction flange",
            "Sleeve screw",
        ),
        matching(
            "Wheel flange",
            "Tread ring",
            "Spoke",
            "Rim lip",
            "Drive web",
            "Guide horn",
            "Cleat",
            "Band_",
        ),
    ),
    (
        matching(
            "Bogie cheek",
            "Forged arm",
            "Fulcrum cap",
            "Half spindle",
            "Rocker pin",
            "Arm boss",
        ),
        matching("Guide horn", "Cleat", "Drive web", "Band_"),
    ),
    (matching("Guide horn"), matching("Tread ring", "Wheel flange", "Wheel barrel")),
    (
        matching("Sliding shoe", "Spring mandrel", "Moving perch"),
        matching(
            "Longeron",
            "Rear tie",
            "Upper slider rail",
            "Lower slider rail",
            "Threaded sleeve",
            "Preload nut",
            "Tray guide",
            "Rear bulkhead",
        ),
    ),
    (
        matching("Band_", "Cleat", "Grip block", "Grip rib", "Centre lug"),
        matching(
            "Bumper",
            "Crash rail",
            "Recovery bow",
            "Corner guard",
            "Nose valance",
            "Side sill",
            "Sill trim",
            "Engine skirt",
            "Hatch",
            "Deck lip",
            "Front guard",
            "Guard flute",
            "Service skirt",
            "Quarter turn fastener",
        ),
    ),
]


def bounds_mm(o):
    points = [o.matrix_world @ Vector(c) * 1000 for c in o.bound_box]
    return [(min(v[i] for v in points), max(v[i] for v in points)) for i in range(3)]


def near(a, b):
    assert abs(a - b) < 0.001, (a, b)


def equipment():
    for name, size in [("2S pack", (93, 32, 18)), ("ER6", (25, 43, 15))]:
        for (low, high), nominal in zip(bounds_mm(objects[name]), size):
            near(high - low, nominal)

    stagger = (position("Mini16_R").y - position("Mini16_L").y) * 1000
    near(stagger, manifest["equipment"]["motor_stagger_mm"])
    assert stagger > 24
    for s, sign in [("L", -1), ("R", 1)]:
        for station, pivot in [(1, "Countershaft_"), (2, "Sprocket_")]:
            for x in (45, 69):
                name = f"Bearing_{s}_{station}_{x}"
                outer, inner = objects[name], objects[name + "_inner"]
                assert outer.parent == objects["Neve_360"]
                assert inner.parent == objects[pivot + s]
                near((position(name) - position(inner.name)).length * 1000, 0)
                for (lo, hi), nominal in zip(bounds_mm(outer), (5, 14, 14)):
                    near(hi - lo, nominal)
                near(
                    min(hypot(v.co.y, v.co.z) for v in inner.data.vertices) * 1000, 3.5
                )
        for name, lo, hi, pivot in [
            ("Counter shim in", 47.54, 48.35, "Countershaft_"),
            ("Counter distance sleeve", 55.65, 58, "Countershaft_"),
            ("Counter shim out", 66, 66.46, "Countershaft_"),
            ("Output distance sleeve", 47.56, 57.95, "Sprocket_"),
            ("Output shim", 66.05, 66.44, "Sprocket_"),
        ]:
            spacer = objects[name + "_" + s]
            assert spacer.parent == objects[pivot + s]
            start, stop = sorted(sign * x for x in bounds_mm(spacer)[0])
            near(start, lo)
            near(stop, hi)
        housing = objects["Mini16_" + s]
        rotor = objects["Rotor_" + s]
        assert housing["part"] == "Hobbywing 30120403"

        def child(parent, prefix):
            (obj,) = [o for o in parent.children if o.name.startswith(prefix)]
            return obj

        def stations(o):
            return sorted(sign * x for x in bounds_mm(o)[0])

        can = child(housing, "Fusion envelope")
        near(stations(can)[0], 1)
        near(stations(can)[1], 43)
        for low, high in bounds_mm(child(housing, "Controller sleeve"))[1:]:
            near(high - low, 24)
        for i in (1, 2):
            near(
                1000 * rotor.matrix_world.translation[i],
                1000 * housing.matrix_world.translation[i],
            )
        shaft = child(rotor, "Rotor shaft")
        tooth = objects["Pinion_" + s]
        assert tooth.parent == rotor
        near(stations(shaft)[0], 43)
        near(stations(shaft)[1], 56.5)
        near(stations(tooth)[0], 48.6)
        near(stations(tooth)[1], 55.4)
        # Check the shaft flat and D bore at rest in rotor coordinates.
        flats = [
            v.co.z * 1000 for v in shaft.data.vertices if sign * v.co.x * 1000 > 47.99
        ]
        near(max(flats) - min(flats), 2)
        bore = [
            (tooth.matrix_local @ v.co) * 1000
            for v in tooth.data.vertices
            if hypot(v.co.y, v.co.z) < 0.002
        ]
        near(max(v.z for v in bore), max(flats))
        near(max(hypot(v.y, v.z) for v in bore), 1.15)
        bolts = [
            o.matrix_world.translation * 1000
            for o in matching("Face screw")
            if o.location.x * sign > 0
        ]
        a, b = bolts
        near((a - b).length, 17)
        for i in (1, 2):
            near((a[i] + b[i]) / 2, 1000 * housing.matrix_world.translation[i])
        # The right signal plug has only return and signal. Its positive
        # ends in an insulated cap. No parallel BEC connection is intended.
        for j in range(3):
            wire = surface(objects[f"PWM {s}{j}"])
            endpoint = "BEC insulated end" if s == "R" and j == 1 else "PWM plug " + s
            assert wire.overlap(surface(objects[endpoint])), (s, j, endpoint)
        for name, endpoint in [
            ("AUX wire " + s, "AUX plug " + s),
            ("Switch harness " + s, "SET switch " + s),
        ]:
            lead = surface(objects[name])
            assert lead.overlap(surface(can)) and lead.overlap(
                surface(objects[endpoint])
            ), name
        for j in range(2):
            branch = surface(objects[f"Branch {s}{j}"])
            assert branch.overlap(
                surface(objects["Power splitter"])
            ) and branch.overlap(surface(objects["EC2 branch " + s]))
            lead = surface(objects[f"ESC supply {s}{j}"])
            assert lead.overlap(surface(can)) and lead.overlap(
                surface(objects["EC2 branch " + s])
            )
    for j in range(2):
        for name, other in [("Pack lead ", "2S pack"), ("Main bus ", "Power splitter")]:
            cable = surface(objects[name + str(j)])
            assert cable.overlap(surface(objects["Power plug XT60"])) and cable.overlap(
                surface(objects[other])
            )
    lengths = manifest["routed_lengths_mm"]
    longest = max(lengths[f"ESC supply {s}{j}"] for s in "LR" for j in range(2))
    assert longest < 150 and max(lengths["Pack lead " + j] for j in "01") < 80
    print(
        "Drive stagger (mm), longest supply route (mm), nominal spare (mm)",
        stagger,
        longest,
        round(150 - longest, 1),
        flush=True,
    )


def inspect_teeth():
    # Measure the actual tip vertices on the two bands. Check the tooth
    # trace along X in pitch-circle mm independently of object properties.
    for pin, wheel in gear_sets:
        for gear in (pin, wheel):
            n = gear["teeth"]
            beta = n in (16, 81)
            r = 31.5 * n / (97 if beta else 90)
            tip = r + (0.6 if beta else 0.7)
            near(bounds_mm(gear)[0][1] - bounds_mm(gear)[0][0], 6.8 if beta else 7.6)
            rings = {}
            for v in gear.data.vertices:
                x, y, z = v.co * 1000
                if abs(hypot(y, z) - tip) < 0.0001:
                    rings.setdefault(round(x, 4), []).append(atan2(z, y))
            assert all(len(row) == 3 * n for row in rings.values())
            if beta:
                assert len(rings) == 18 and min(abs(x) for x in rings) == 0.4
                for sign in (-1, 1):
                    start = rings[sign * 0.4][0]
                    for i in range(9):
                        # Keep the same vertex index across adjacent rings.
                        angle = rings[sign * round(0.4 + i * 0.375, 4)][0] - start
                        travel = r * ((angle + pi) % (2 * pi) - pi)
                        near(
                            travel, (1 if gear == pin else -1) * i * 0.375 * 0.41442786
                        )
            else:
                assert sorted(rings) == [-3.8, 3.8]
                near(rings[-3.8][0], rings[3.8][0])
    print(
        "Measured double helix bands, centre relief and spur output widths", flush=True
    )


equipment()
inspect_teeth()
wires = [objects[name] for name in manifest["routed_lengths_mm"]]
static_checks = [
    *[([wire], wires[i + 1 :]) for i, wire in enumerate(wires)],
    (
        wires,
        matching(
            "Cassette",
            "Gear cradle",
            "Service deck",
            "Rail splice",
            "Engine skirt",
            "Hatch",
            "Motor fin",
            "Drive end",
            "Cab foot",
            "Front cab seat",
            "Deck lip",
            "Sill trim",
            "Side sill",
            "Face screw",
        ),
    ),
    (
        matching(
            "ER6",
            "2S pack",
            "Fusion envelope",
            "Controller sleeve",
            "Drive end",
            "Motor fin",
        ),
        matching(
            "Hatch",
            "Engine skirt",
            "Deck lip",
            "Gear cradle",
            "Cassette roof",
            "Upper shield",
            "Buckle",
            "Tray guide",
            "Front guard",
            "Service deck",
        ),
    ),
    (
        matching("BEC insulated end", "PWM R1"),
        matching("PWM plug", "PWM socket", "ER6"),
    ),
    (
        matching("Pack lead", "Main bus", "Power plug", "Balance", "Strap", "2S pack"),
        matching("Engine skirt", "Hatch", "Tray guide", "Adjuster", "Threaded sleeve"),
    ),
    (matching("2S pack"), matching("Preload nut", "Idler return", "Sliding shoe")),
]


def check_pairs(pairs):
    trees = {o: surface(o) for p in pairs for group in p for o in group}
    for first, second in pairs:
        for a in first:
            for b in second:
                if trees[a].overlap(trees[b]):
                    raise AssertionError((scene.frame_current, a.name, b.name))


check_pairs(static_checks)
extent = (
    lambda o: max(abs((o.matrix_world @ Vector(corner)).x) for corner in o.bound_box)
    * 1000
)
outer = max(map(extent, matching("Cleat")))
moving = matching(
    "Torsion housing",
    "Pivot shaft",
    "Bogie cheek",
    "Elastomer",
    "Reaction flange",
    "Forged arm",
    "Rocker pin",
    "Pivot cap",
    "Fulcrum cap",
)
guarded = max(map(extent, moving))
hubs = max(
    map(extent, matching("Recessed retainer", "Hub cap", "Hub nut", "Half spindle"))
)
assert guarded < outer - 20 and hubs < outer - 2, (outer, guarded, hubs)

chords, slides, strokes, ratios = [], [], [], []
drive_trace = []
for f in range(1, 98):
    scene.frame_set(f)
    check_pairs(checks)
    rotations = []
    for s, sign in [("L", -1), ("R", 1)]:
        slides.append(-position("Idler_" + s).y * 1000)
        points = [position(f"Shoe_{s}_{j:02}") for j in range(52)]
        chords.extend(
            (a - b).length * 1000 for a, b in zip(points, points[1:] + points[:1])
        )
        for k in (-1, 1):
            band = objects[f"Band_{s}_{k}"]
            keys = band.data.shape_keys
            assert abs(keys.eval_time - keys.key_blocks[f - 1].frame) < 0.001
            for i, point in enumerate(points):
                # Check that each cleat actually lands on the corresponding moving web.
                target = point + Vector((k * 0.032, 0, 0))
                if i == 0:
                    tree = surface(band)
                assert tree.find_nearest(target)[3] < 0.0012, (s, f, i)
        for zone in ("front", "rear"):
            suffix = s + "_" + zone
            arm = position("Arm_" + suffix)
            anchor = position("Anchor_" + suffix)
            rocker = position("Rocker_" + suffix)
            assert hypot(arm.y - anchor.y, arm.z - anchor.z) < 1e-6
            assert abs((arm - rocker).length * 1000 - hypot(51, 28)) < 0.001
            strokes.append(rocker.z * 1000 - 34)
        angle = objects["Sprocket_" + s].rotation_euler.x - pi / 12
        ratios.append(abs(objects["Rotor_" + s].rotation_euler.x - 20.25 * angle))
        assert abs(objects["Countershaft_" + s].rotation_euler.x + 4 * angle) < 1e-5
        rotations.append(angle)
    drive_trace.append(rotations)
    for a, b in gear_sets:
        expected = (16, 81) if a.name.startswith("Pinion_") else (18, 72)
        assert (a["teeth"], b["teeth"]) == expected
        assert (
            abs(
                (a.matrix_world.translation - b.matrix_world.translation).length * 1000
                - 31.5
            )
            < 0.001
        )
    if f % 24 == 0:
        print("Through frame", f, flush=True)
for start, end, signs in [(0, 40, (-1, -1)), (40, 68, (-1, 1)), (68, 96, (1, 1))]:
    for i in (0, 1):
        assert (drive_trace[end][i] - drive_trace[start][i]) * signs[i] > 1
assert max(ratios) < 2e-5
assert 13.7 < min(chords) and max(chords) < 14.01
assert max(slides) - min(slides) > 0.5
assert 9 < max(strokes) < 10
print("97 poses, 4 gear pairs, forward / counter-rotation / reverse")
print("Lateral half widths, cleat, hub and suspension (mm)", outer, hubs, guarded)
print("Maximum 20.25:1 angle residual (rad)", max(ratios))
print("Shoe chord range (mm)", min(chords), max(chords))
print("Equalizer vertical rise (mm)", max(strokes))
print("Idler centre range behind datum (mm)", min(slides), max(slides))
print("Selected surface intersection tests passed")
