"""Build the original OpenRC unpowered trainer. See README.md for the Blender command."""
from pathlib import Path
from math import cos, sin, pi, sqrt, radians
import json
import sys

import bpy
import bmesh
from mathutils import Vector

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
from verify import verify


G = json.loads((HERE / "geometry.json").read_text())
W, T, F = G["wing"], G["tail"], G["fin"]
assert W["incidence_deg"] == W["washout_deg"] == 0, "This loft requires untwisted wings"
out = Path(sys.argv[sys.argv.index("--") + 1]).resolve()
out.mkdir(parents=True, exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
collection = bpy.data.collections.new("EXPORT_aircraft")
bpy.context.scene.collection.children.link(collection)

# Linear colours for the upper sunburst, dark underside and contrasting tip bars.
IVORY = (.95, .95, .90, 1)
PAPAYA = (1, .15, .008, 1)
INK = (.009, .028, .074, 1)
AQUA = (.016, .60, .68, 1)
GLASS = (.018, .066, .11, 1)


def appearance(name, roughness):
    material = bpy.data.materials.new(name)
    material.use_backface_culling = True
    tree = material.node_tree
    shader = tree.nodes.get("Principled BSDF")
    shader.inputs["Roughness"].default_value = roughness
    paint = tree.nodes.new("ShaderNodeVertexColor")
    paint.layer_name = "Finish"
    tree.links.new(paint.outputs["Color"], shader.inputs["Base Color"])
    return material


foam = appearance("Satin", .39)
glazing = appearance("Smoked", .16)


def xyz(aft, right, up):
    return Vector((right, -aft, up))


def part(name, section=None, mesh=None, parent=None):
    obj = bpy.data.objects.new(name, mesh)
    collection.objects.link(obj)
    if parent:
        obj.parent = parent
    if section:
        obj["openrc_section"] = section
    return obj


root = part("Trainer")
rig = {}


def hinge(role, section, pivot, axis, travel):
    obj = part(role + "_hinge", section, parent=root)
    obj.location = pivot
    obj.rotation_mode = "QUATERNION"
    obj.rotation_quaternion = Vector((1, 0, 0)).rotation_difference(axis.normalized())
    bpy.context.view_layer.update()
    rig[obj.name] = (pivot, axis.normalized(), travel, section)
    return obj


def loft(name, section, rings, paint, parent=None, material=foam):
    """Join equally sampled rings with hard caps. Paint is per face and needs no maps."""
    parent = parent or root
    n = len(rings[0])
    inv = parent.matrix_world.inverted()
    verts = [inv @ v for ring in rings for v in ring]
    faces, colours = [], []
    for i in range(len(rings) - 1):
        for j in range(n):
            k, l = i * n + j, i * n + (j + 1) % n
            faces.append((k, l, l+n, k+n))
            colours.append(paint(i, j))
    faces.extend([tuple(range(n)), tuple(range(len(verts)-n, len(verts)))])
    colours.extend([paint(0, 0), paint(len(rings)-2, 0)])
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(verts, [], faces)
    assert not mesh.validate(), name
    mesh.materials.append(material)
    attr = mesh.color_attributes.new(name="Finish", type="BYTE_COLOR", domain="CORNER")
    for face, colour in zip(mesh.polygons, colours):
        face.use_smooth = len(face.vertices) == 4
        for loop in face.loop_indices:
            attr.data[loop].color = colour
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    assert all(e.is_manifold for e in bm.edges) and bm.calc_volume(signed=True) > 0, name
    bm.to_mesh(mesh)
    bm.free()
    mesh.set_sharp_from_angle(angle=radians(46))
    return part(name, section, mesh, parent)


def oval(name, section, stations, paint, material=foam):
    angles = [2*pi*j/40 for j in range(40)]
    rings = [[xyz(x, w*cos(a), z+h*sin(a)) for a in angles] for x, z, w, h in stations]
    loft(name, section, rings, paint, material=material)


def fuselage():
    r = G["width"]/2
    # Longitudinal stations (aft, centre height, half width, half height).
    oval("Pod_and_boom", "core", [
        (G["nose_x"], -.028, .001, .001), (-.298, -.028, .008, .008),
        (-.292, -.028, .015, .015), (-.280, -.028, .021, .021),
        (-.255, -.028, .027, .027), (-.234, -.028, .030, .030),
        (-.229, -.028, .031, .031), (-.195, -.028, .034, .035),
        (-.135, -.028, .038, .042), (-.05, -.028, r, .047),
        (.035, -.028, r, .048), (.12, -.028, .039, .046),
        (.165, -.027, .037, .044), (.22, -.026, .032, .039),
        (.29, -.023, .025, .031), (.35, -.02, .020, .025),
        (.43, -.016, .015, .019), (.59, -.008, .010, .012),
        (.685, .000, .010, .013), (.750, .001, .011, .012),
        (.77, .001, .009, .013), (.785, .003, .005, .006)],
        lambda i, j: PAPAYA if i < 5 else INK if i == 5 or 22 <= j < 38
        else AQUA if j in (21, 38) else IVORY)
    oval("Cockpit", "canopy", [
        (-.232, -.004, .009, .009), (-.203, .001, .021, .014),
        (-.160, .006, .029, .025), (-.126, .008, .031, .032),
        (-.09, .009, .032, .035), (-.055, .009, .031, .033),
        (-.024, .009, .029, .027), (-.012, .009, .027, .023),
        (-.008, .009, .026, .021), (.012, .010, .021, .014),
        (.025, .010, .013, .008)], lambda i, j: IVORY if i == 7 else GLASS, glazing)
    _, b, z = G["supports"]["front_right"]
    rings = []
    for x, dz in [(-.085, .023), (-.07, .008), (G["supports"]["front_right"][0], 0),
                  (G["supports"]["rear_right"][0], 0), (.19, .014)]:
        rings.append([xyz(x, y, h) for y, h in [(-b, z+dz), (b, z+dz),
                      (b+.002, z+dz+.003), (b, -.046), (-b, -.046), (-b-.002, z+dz+.003)]])
    loft("Belly_runner", "core", rings, lambda i, j: INK)


def section_ring(le, chord, span, z, thickness, start, end, vertical=False, camber=0):
    # Cosine samples, rounded leading edge and finite trailing edge.
    coords = [start+(end-start)*(.5-.5*cos(pi*j/24)) for j in range(25)]
    # Pin the leading-edge trim stripe to the same chord fraction on both
    # the full sections and the sections truncated by the aileron cutout.
    if camber and start == 0:
        coords[6] = .115
    ring = []
    for side in [1, -1]:
        for u in (coords if side == 1 else reversed(coords)):
            t = 5*thickness*(.2969*sqrt(u)-.126*u-.3516*u*u+.2843*u**3-.1015*u**4)
            h = 4*camber*u*(1-u)*chord + side*max(.00025, t*chord)
            x = le + chord*u
            ring.append(xyz(x, h, z) if vertical else xyz(x, span, z+h))
    return ring


def wing(side, sign):
    role, section = "aileron_" + side, "wing_" + side
    span = W["span"]/2
    a, b = W["aileron_start"], W["aileron_end"]
    split = 1-W["aileron_fraction"]
    camber = .012

    def station(y):
        f = y/span
        c = W["root_chord"]*(1-f) + W["tip_chord"]*f
        return W["tip_le"]*f, c, y*sign, W["tip_rise"]*f

    def pivot(y):
        x, c, r, z = station(y)
        return xyz(x+c*split, r, z+4*camber*split*(1-split)*c)

    axis = sign*(pivot(b)-pivot(a))
    joint = hinge(role, section, pivot(a), axis, W["aileron_deg"])
    stripes = [.16, .22, .48, .55, .56, .59, .71, .75, .765, .81]

    def panel(name, lo, hi, kind):
        ys = [lo] + [y for y in stripes if lo < y < hi] + [hi]
        rings = []
        for y in ys:
            x, c, r, z = station(y)
            start = split+.001/c if kind == "control" else 0
            end = split-.001/c if kind == "fixed" else 1
            rings.append(section_ring(x, c, r, z, W["thickness_ratio"], start, end, camber=camber))

        def stripe(i, j):
            y = (ys[i]+ys[i+1])/2
            if y > .81 or .71 < y < .75:
                return PAPAYA
            if j >= 25:
                return IVORY if .48 < y < .55 or .16 < y < .22 else INK
            if .75 < y < .765 or .55 < y < .56:
                return INK
            if .56 < y < .59:
                return AQUA
            if kind != "control" and j < 6:
                return PAPAYA
            return IVORY
        loft(name, section, rings, stripe, joint if kind == "control" else root)

    panel("Inner_" + side, 0, a, "full")
    panel("Outer_" + side, a-.00015, b+.00015, "fixed")
    panel("Tip_" + side, b, span, "full")
    panel(role, a+.001, b-.001, "control")


def tail():
    h, v = "horizontal_tail", "vertical_tail"
    c, z, le = T["chord"], T["z"], T["le"]
    x = le + c - T["elevator_chord"]
    e = hinge("elevator", h, xyz(x, 0, z), xyz(0, 1, 0), T["elevator_deg"])
    r = hinge("rudder", v, xyz(F["hinge_x"], 0, F["root_z"]), xyz(0, 0, 1), F["rudder_deg"])
    tip = T["span"]/2
    fixed = [section_ring(le, c, y, z, .085, 0, (x-le-.0008)/c)
             for y in (-tip, -.22, -.20, .20, .22, tip)]
    loft("Stabilizer", h, fixed, lambda i, j: PAPAYA if i in (0, 4) else INK if j >= 25 else IVORY)
    for sign, side in [(-1, "left"), (1, "right")]:
        blades = [section_ring(le, c, sign*y, z, .085, (x-le+.0008)/c, 1)
                  for y in (.028, .22, tip)]
        loft("Elevator_" + side, h, blades, lambda i, j: PAPAYA if i else INK if j >= 25 else IVORY, e)
    fin, rudder = [], []
    for z in (.004, F["root_z"], .11, .12, .145, .16, F["tip_z"]):
        f = max(0, (z-F["root_z"])/(F["tip_z"]-F["root_z"]))
        le = F["root_le"]*(1-f)+F["tip_le"]*f
        chord = F["hinge_x"]+F["rudder_chord"]-le
        split = (F["hinge_x"]-le)/chord
        fin.append(section_ring(le, chord, 0, z, .09, 0, split-.0015/chord, True))
        if z >= F["root_z"]:
            rudder.append(section_ring(le, chord, 0, z, .09, split+.0015/chord, 1, True))
    palette = [IVORY, IVORY, AQUA, INK, IVORY, PAPAYA]
    loft("Fin", v, fin, lambda i, j: palette[i])
    loft("Rudder", v, rudder, lambda i, j: palette[i+1], r)


fuselage()
wing("left", -1)
wing("right", 1)
tail()
bpy.context.view_layer.update()
# Leave a shared, padded UV atlas for later painted finishes.
for obj in collection.objects:
    if obj.type == "MESH":
        obj.select_set(True)
        bpy.context.view_layer.objects.active = obj
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.uv.smart_project(angle_limit=radians(65), island_margin=.002)
bpy.ops.object.mode_set(mode="OBJECT")
bpy.ops.object.select_all(action="DESELECT")
bpy.ops.wm.save_as_mainfile(filepath=str(out/"trainer.blend"), compress=True)
bpy.ops.export_scene.gltf(filepath=str(out/"trainer.glb"), export_format="GLB", export_yup=True,
                          export_apply=True, export_extras=True, export_animations=False)

# Reimport after writing. The source scene cannot establish exported transforms.
verify(out, G, rig)
