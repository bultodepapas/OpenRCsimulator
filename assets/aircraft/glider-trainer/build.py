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
from verify import tree, verify


G = json.loads((HERE / "geometry.json").read_text())
W, T, F = G["wing"], G["tail"], G["fin"]
assert W["incidence_deg"] == W["washout_deg"] == 0, "This loft requires untwisted wings"
out = Path(sys.argv[sys.argv.index("--") + 1]).resolve()
out.mkdir(parents=True, exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
collection = bpy.data.collections.new("EXPORT_aircraft")
bpy.context.scene.collection.children.link(collection)

# Solar 18. All swatches are opaque linear RGB. Gradients are sampled in
# aircraft space at the mesh corners before the moving parts enter hinge space.
IVORY = (.98, .99, 1, 1)
INK = (.004, .010, .035, 1)
COBALT = (.003, .075, .53, 1)
SKY = (.003, .34, .89, 1)
GOLD = (1, .56, .001, 1)
PAPAYA = (1, .125, .003, 1)
VERMILION = (.94, .019, .003, 1)
ALLOY = (.42, .53, .59, 1)
GRAPHITE = (.023, .043, .056, 1)


def blend(a, b, t):
    t = min(1, max(0, t))
    return tuple(x + (y-x)*t for x, y in zip(a, b))


def sunlight(p):
    # Yellow at the leading edge through orange to a vermilion trailing edge.
    u = abs(p.x)/(W["span"]/2)
    chord = W["root_chord"]*(1-u) + W["tip_chord"]*u
    depth = (-p.y-W["tip_le"]*u)/chord
    if depth < .30:
        return blend(GOLD, PAPAYA, depth/.30)
    return blend(PAPAYA, VERMILION, (depth-.30)/.70)


def ocean(p):
    return blend(COBALT, INK, (-p.y-.035)/.15)


def glass(p):
    return blend((.003, .009, .022, 1), (.006, .085, .15, 1), (p.z-.005)/.039)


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


foam = appearance("Satin", .31)
glazing = appearance("Smoked", .12)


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
    """Join equally sampled rings with hard caps. Faces accept a flat colour or a gradient."""
    parent = parent or root
    n = len(rings[0])
    inv = parent.matrix_world.inverted()
    points = [v for ring in rings for v in ring]
    verts = [inv @ v for v in points]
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
            point = points[mesh.loops[loop].vertex_index]
            attr.data[loop].color = colour(point) if callable(colour) else colour
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    assert all(e.is_manifold for e in bm.edges) and bm.calc_volume(signed=True) > 0, name
    bm.to_mesh(mesh)
    bm.free()
    mesh.set_sharp_from_angle(angle=radians(46))
    return part(name, section, mesh, parent)


def oval(name, section, stations, paint, material=foam, steps=40, right=0):
    angles = [2*pi*j/steps for j in range(steps)]
    rings = [[xyz(x, right+w*cos(a), z+h*sin(a)) for a in angles] for x, z, w, h in stations]
    return loft(name, section, rings, paint, material=material)


def attach(base, *parts):
    """Batch closed details into their carrier without adding glTF primitives."""
    bpy.context.view_layer.update()
    bpy.ops.object.select_all(action="DESELECT")
    base.select_set(True)
    bpy.context.view_layer.objects.active = base
    connected = [tree(base)]
    for obj in parts:
        assert obj.parent == base.parent and obj["openrc_section"] == base["openrc_section"]
        shell = tree(obj)
        assert any(shell.overlap(other) for other in connected), obj.name
        connected.append(shell)
        obj.select_set(True)
    bpy.ops.object.join()
    base.select_set(False)


def fastener(section, x, y, z, radius, sign):
    # Recessed socket surrounded by a bevelled metal head.
    rings = [[xyz(x+r*radius*cos(j*pi/6), y+r*radius*sin(j*pi/6), z+sign*h*radius)
              for j in range(12)] for r, h in [(1, -.45), (1, 0), (.85, .15), (.44, .15), (.4, .01)]]
    return loft("Fastener", section, rings, lambda i, j: ALLOY if i in (1, 2) else GRAPHITE)


def servo(section, panel, blade, center):
    """Streamlined underside cover and the matching moving horn fairing."""
    x, y, z = -center.y, center.x, center.z
    cover = oval("Servo_cover", section, [
        (x+dx, z+dz, w, h) for dx, dz, w, h in [
            (-.072, -.007, .003, .002), (-.070, -.007, .011, .003),
            (-.066, -.007, .015, .004), (-.063, -.007, .016, .0045),
            (-.038, -.006, .016, .004), (-.035, -.006, .014, .0038),
            (-.032, -.006, .006, .003)]],
        lambda i, j: GRAPHITE if i in (0, 5) else ALLOY, steps=16, right=y)
    blister = oval("Drive_shroud", section, [
        (x+dx, z+dz, w, h) for dx, dz, w, h in [
            (-.060, -.010, .002, .001), (-.053, -.010, .005, .003),
            (-.042, -.010, .006, .006), (-.030, -.009, .006, .009),
            (-.015, -.008, .005, .010), (-.007, -.008, .004, .009)]],
        lambda i, j: GRAPHITE if i == 4 else IVORY, steps=16, right=y)
    screws = [fastener(section, x-.057, y+offset, z-.011, .002, -1) for offset in (-.008, .008)]
    attach(panel, cover, blister, *screws)

    # Leave the actuation gap open at both travel limits. No simulated pushrod.
    horn = [[xyz(x+dx, y+w*cos(j*pi/6), z+dz+h*sin(j*pi/6)) for j in range(12)]
            for dx, dz, w, h in [(.004, -.008, .003, .008), (.007, -.008, .004, .009),
                                 (.014, -.005, .003, .006), (.021, -.002, .002, .002)]]
    attach(blade, loft("Horn", section, horn, lambda i, j: PAPAYA if i < 2 else GRAPHITE, blade.parent))


def fuselage():
    r = G["width"]/2

    def fuselage_paint(i, j):
        if i < 5:
            return lambda p: blend(VERMILION, GOLD, (p.z+.055)/.054)
        if i == 5 or 23 <= j <= 36:
            return INK
        if j in (22, 37):
            return GOLD
        if j in (21, 38):
            return PAPAYA
        if j in (0, 19, 20, 39):
            return ocean
        return IVORY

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
        fuselage_paint)
    # The rolled sill sits inside the pod. The crown fades into the wing saddle.
    oval("Cockpit", "canopy", [
        (-.235, -.005, .006, .006), (-.231, -.005, .011, .009),
        (-.220, -.004, .017, .013), (-.198, -.003, .022, .021),
        (-.165, -.002, .027, .032), (-.130, -.001, .0305, .041),
        (-.090, .000, .032, .044), (-.065, .001, .032, .042),
        (-.038, .001, .031, .038), (-.018, .002, .029, .033),
        (-.007, .003, .026, .029), (-.003, .004, .024, .027),
        (.007, .006, .019, .023), (.015, .010, .010, .015)],
        lambda i, j: GRAPHITE if i in (0, 1, 10, 11, 12) or j in (0, 19)
        else ALLOY if j in (1, 18) else glass, glazing)
    saddle = oval("Wing_saddle", "core", [
        (-.031, -.007, .024, .021), (-.012, -.005, .034, .029),
        (.008, -.005, .046, .035), (.035, -.005, .054, .035),
        (.086, -.005, .056, .033), (.155, -.006, .052, .030),
        (.212, -.010, .047, .028), (.235, -.014, .041, .027),
        (.26, -.016, .033, .023), (.302, -.019, .021, .019)],
        lambda i, j: GOLD if j in (6, 9) else ocean if j in (7, 8) else IVORY, steps=32)
    attach(saddle, fastener("core", .035, 0, .0304, .005, 1),
           fastener("core", .155, 0, .0244, .005, 1))
    _, b, z = G["supports"]["front_right"]
    rings = []
    for x, dz in [(-.085, .023), (-.07, .008), (G["supports"]["front_right"][0], 0),
                  (G["supports"]["rear_right"][0], 0), (.19, .014)]:
        rings.append([xyz(x, y, h) for y, h in [(-b, z+dz), (b, z+dz),
                      (b+.002, z+dz+.003), (b, -.046), (-b, -.046), (-b-.002, z+dz+.003)]])
    loft("Belly_runner", "core", rings, lambda i, j: INK)


# The same samples on adjacent panels keep the leading edge and trim continuous.
# A separate short grid covers the nearly flat region behind each hinge.
FORE = (0, .006, .015, .032, .055, .080, .11, .15, .20, .26, .33, .395, .475, .54, .625, .69)
AFT = (0, .08, .26, .5, .75, .94, 1)


def profile(u, chord, thickness, side, camber=0):
    t = 5*thickness*(.2969*sqrt(u)-.126*u-.3516*u*u+.2843*u**3-.1015*u**4)
    return 4*camber*u*(1-u)*chord + side*max(.00025, t*chord)


def ring(samples, point):
    return [point(u, 1) for u in samples] + [point(u, -1) for u in reversed(samples)]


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

    # Each tuple is a paint boundary at the leading and trailing edges in metres.
    # Both sides of the aileron gap evaluate the same curve at the hinge.
    inner = [(0, 0), (.056, .045), (.295, .065), (.303, .071),
             (.322, .078), (.333, .153), (.344, .226), (a, a)]
    # The fixed skin overlaps each end cap by 0.15 mm. The blade clears both by 1 mm.
    outer = [(a-.00015, a-.00015), (.456, .526), (.464, .585), (.476, .594),
             (.501, .607), (.518, .718), (.537, .739), (.582, .748),
             (.623, .759), (.739, .814), (.759, .825), (b+.00015, b+.00015)]

    def panel(name, lines, top, bottom, *, full=False, moving=False):
        # Read 18 from behind. On the port wing increasing span goes right to left.
        # The digits use the five rows from 33 to 69 percent chord.
        digits = ("110111", "010101", "010111", "010101", "010111")
        numbered = not full and not moving and side == "left"
        if numbered:
            marks = [(y-.014, y+.015) for y in (.387, .400, .418, .431, .440, .453, .463)]
            lines = lines[:1] + marks + lines[1:]
            top = [top[0]]*len(marks) + top
            bottom = [bottom[0]]*len(marks) + bottom
        samples = AFT if moving else FORE + ((split, .84, .92, .98, 1) if full else (split,))

        assert len(top) == len(bottom) == len(lines)-1

        def point(line, u, face):
            t = split + (1-split)*u if moving else u
            y = line[0] + (line[1]-line[0])*t*(1.6-.6*t)
            x, c, r, z = station(y)
            if moving:
                t += .001*(1-u)/c
            elif not full and u == split:
                t -= .001/c
            return xyz(x+c*t, r, z+profile(t, c, W["thickness_ratio"], face, camber))

        rings = [ring(samples, lambda u, face: point(line, u, face)) for line in lines]

        def paint(i, j):
            if j >= len(samples):
                return bottom[i]
            if numbered and i <= 7 and 9 <= j <= 15:
                if 1 <= i <= 6 and 10 <= j < 15 and digits[j-10][-i] == "1":
                    return IVORY
                return ocean
            # The starboard flag follows the sweep through the aileron.
            if side == "right" and not full and 5 <= i <= 7:
                row = (6 if j < 3 else 7) if moving else sum(j >= k for k in (6, 8, 10, 12, 14))
                return IVORY if (i+row) % 2 else INK
            if not moving and j < 4:
                return GOLD
            if not moving and j == 4:
                return PAPAYA
            return top[i]
        return loft(name, section, rings, paint, joint if moving else root)

    panel("Inner_" + side, inner, [IVORY, ocean, IVORY, sunlight, IVORY, IVORY, IVORY],
          [INK, INK, INK, GOLD, GOLD, GOLD, INK], full=True)
    top = [IVORY, sunlight, IVORY, ocean, ocean, IVORY, SKY, IVORY, sunlight, INK, sunlight]
    bottom = [INK, IVORY, IVORY, IVORY, INK, INK, INK, INK, GOLD, INK, INK]
    fixed = panel("Outer_" + side, outer, top, bottom)
    ends = [(a+.001, a+.001)] + outer[1:-1] + [(b-.001, b-.001)]
    blade = panel(role, ends, top, bottom, moving=True)
    servo(section, fixed, blade, pivot(.470))

    # Roll the trailing corner around the prescribed outer leading-edge point.
    tip_samples = FORE + (split, .84, .92, .98, 1)
    tips = []
    for y, fraction in [(b, 1), (.872, .982), (.882, .925), (.890, .823),
                        (.896, .665), (.899, .455), (span, .21)]:
        x, c, r, z = station(y)
        # Ease the nose of the cap forward just before it curls into the tip.
        x -= .0035*sin(pi*(1-fraction)/.79)
        c *= fraction

        def cap(u, face):
            return xyz(x+c*u, r, z+profile(u, c, W["thickness_ratio"], face, camber))

        tips.append(ring(tip_samples, cap))
    loft("Tip_" + side, section, tips, lambda i, j: sunlight if j < len(tip_samples) else INK)


def tail():
    h, v = "horizontal_tail", "vertical_tail"
    c, z, le = T["chord"], T["z"], T["le"]
    x = le + c - T["elevator_chord"]
    e = hinge("elevator", h, xyz(x, 0, z), xyz(0, 1, 0), T["elevator_deg"])
    r = hinge("rudder", v, xyz(F["hinge_x"], 0, F["root_z"]), xyz(0, 0, 1), F["rudder_deg"])
    tip = T["span"]/2
    split = (x-le)/c

    # Trim the stationary and moving skins independently to keep the hinge straight.
    def blade(y, moving):
        cut = max(0, (abs(y)-(tip-.030))/.030)
        end = 1-.275*(1-sqrt(max(0, 1-cut*cut)))
        start, stop = (split+.0008/c, end) if moving else (0, split-.0008/c)
        samples = AFT if moving else FORE + (.79, .90, 1)

        def point(t, face):
            u = start + (stop-start)*t
            height = profile(u, c, .085, face)*(1-.64*cut**4)
            return xyz(le+c*u, y, z+height)
        return ring(samples, point)

    ys = [.028, .172, .185, .191, .212, .222, .250, .264, .273, .278, tip]

    def tail_sun(p):
        return blend(GOLD, VERMILION, (-p.y-le)/c)

    bands = [IVORY, PAPAYA, IVORY, INK, INK] + [tail_sun]*5
    fixed = [blade(y, False) for y in [-y for y in reversed(ys)] + ys]
    colours = bands[::-1] + [IVORY] + bands
    loft("Stabilizer", h, fixed, lambda i, j: INK if j >= len(FORE)+3 and 5 <= i < len(colours)-5
         else colours[i])
    for sign, side in [(-1, "left"), (1, "right")]:
        blades = [blade(sign*y, True) for y in ys]
        loft("Elevator_" + side, h, blades, lambda i, j: INK if j >= len(AFT) and i < 5 else bands[i], e)

    # The fin blends forward into the boom and the rudder has a radiused crown.
    heights = [(.004, 0), (F["root_z"], 0), (.041, 0), (.075, 0),
               (.095, .032), (.107, .035), (.116, .035), (.144, .027),
               (.152, .025), (.185, 0), (.195, 0), (.201, 0), (.204, 0), (F["tip_z"], 0)]

    def fin_blue(p):
        return blend(INK, COBALT, (p.z-.04)/.08)

    def fin_sun(p):
        return blend(VERMILION, GOLD, (p.z-.16)/.045)

    fin_samples = FORE + (.8, .91, 1)

    def flag(i, j, moving=False):
        if i < 4:
            return fin_blue
        if i >= 6:
            return INK if i == 6 else IVORY if i == 7 else fin_sun
        # Mirror chordwise cells on the other face. Eight checks span the fin,
        # followed by four on the rudder, so the rows line up at the hinge.
        count = len(AFT if moving else fin_samples)
        column = min(j, 2*count-2-j)
        cuts = (2, 3, 4) if moving else (6, 9, 11, 13, 15, 16, 17)
        stripe = sum(column >= cut for cut in cuts)
        return IVORY if (stripe+i) % 2 else INK

    def vertical(level, moving):
        base, sweep = level

        def point(t, face):
            u = .6+.4*t if moving else .6*t
            height = base+sweep*u
            f = max(0, (height-F["root_z"])/(F["tip_z"]-F["root_z"]))
            leading = F["root_le"]*(1-f)+F["tip_le"]*f
            if base < F["root_z"]:
                leading -= .047
            cut = max(0, (height-.185)/.020)
            trailing = F["hinge_x"]+F["rudder_chord"]-.031*(1-sqrt(max(0, 1-cut*cut)))
            lo, hi = ((F["hinge_x"]+.0015, trailing) if moving
                      else (leading, F["hinge_x"]-.0015))
            aft = lo+t*(hi-lo)
            chord = trailing-leading
            return xyz(aft, profile((aft-leading)/chord, chord, .09, face), height)
        return ring(AFT if moving else fin_samples, point)

    loft("Fin", v, [vertical(level, False) for level in heights], flag)
    loft("Rudder", v, [vertical(level, True) for level in heights[1:]], lambda i, j: flag(i+1, j, moving=True), r)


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
# Open the editable master with the vertex finish visible and the full span in frame.
for area in bpy.context.screen.areas:
    if area.type == "VIEW_3D":
        view = area.spaces.active
        view.overlay.show_overlays = False
        view.shading.color_type = "VERTEX"
        view.region_3d.view_location = (0, -.22, .03)
        view.region_3d.view_rotation = Vector((-1.1, -1.55, 1.42)).to_track_quat("Z", "Y")
        view.region_3d.view_distance = 2.1
        view.region_3d.view_perspective = "ORTHO"
bpy.ops.wm.save_as_mainfile(filepath=str(out/"trainer.blend"), compress=True)
bpy.ops.export_scene.gltf(filepath=str(out/"trainer.glb"), export_format="GLB", export_yup=True,
                          export_apply=True, export_extras=True, export_animations=False)

# Reimport after writing. The source scene cannot establish exported transforms.
verify(out, G, rig)
