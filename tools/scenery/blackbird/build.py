"""Build the Club visitor with Blender 5.2.2: blender -b --factory-startup -P this_file.

Original geometry in metres (+X nose, +Y up). Proportions and panel treatment
reference NASA's SR-71 three-view (FS-2008-06-030-DFRC, p. 4) and Jim Ross's
oblique flight photograph linked in docs/plans/ambient-flyby.md.
"""
from bisect import bisect_right
from math import sin, pi
from pathlib import Path
import sys

import bpy

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import nacelles

OUTPUT = HERE.parents[2] / "app/data/scenery/blackbird/detailed.glb"
SKIN = "#343941"
CHINE = "#383e46"
BELLY = "#2c3138"
SEAM = "#24292e"
FRAME = "#3e454d"
GLASS = "#384d58"


class Airframe:
    def __init__(self):
        self.vertices = []
        self.indices = {}
        self.faces = []
        self.appearance = []

    def face(self, points, color, smooth=False, finish=0.0):
        corners = []
        for x, y, z in points:
            key = (round(x, 6), round(-z, 6), round(y, 6))
            if key not in self.indices:
                self.indices[key] = len(self.vertices)
                self.vertices.append(key)
            index = self.indices[key]
            if index not in corners:
                corners.append(index)
        if len(corners) >= 3:
            self.faces.append(corners)
            self.appearance.append((color, smooth, finish))


# x, chine half-width, crown half-width, upper spine, keel and chine elevation.
# Width tapers aft to leave a separate pointed sting between the exhausts.
BODY = [
    (-16.365, .018, .014, .27, .245, .256), (-15.96, .21, .17, .38, .13, .23),
    (-15.13, .53, .43, .53, -.06, .16), (-14.12, .79, .60, .67, -.27, .11),
    (-12.8, 1.08, .78, .78, -.48, .09), (-9.2, 1.57, .89, .87, -.65, .08),
    (-5.30, 1.85, .93, .91, -.76, .07), (.10, 1.89, .96, .94, -.82, .055),
    (4.60, 1.87, .95, .96, -.84, .045), (7.70, 1.76, .94, .96, -.83, .04),
    (9.60, 1.57, .89, .86, -.77, .035), (11.45, 1.35, .73, .72, -.65, .035),
    (13.46, .98, .54, .54, -.48, .04), (14.92, .57, .34, .34, -.29, .055),
    (15.61, .23, .16, .20, -.11, .065), (15.88, .065, .046, .117, .021, .068),
    (16.365, .012, .009, .080, .058, .069),
]


def interpolate(rows, value):
    index = max(0, min(len(rows) - 2, bisect_right(rows, (value, float("inf"))) - 1))
    a, b = rows[index:index + 2]
    t = (value - a[0]) / (b[0] - a[0])
    return tuple(i + (j - i) * t for i, j in zip(a[1:], b[1:]))


def body_section(row):
    x, width, core, crown, keel, chine = row
    upper = [(0, crown), (.37*core, crown*.967), (.70*core, crown*.844),
             (.94*core, crown*.627), (1.07*core, crown*.439),
             (core + .48*(width-core), chine + .17*(crown-chine)),
             (width*.963, chine+.034*width), (width, chine)]
    lower = [(width*.95, chine-.055*width), (core+.43*(width-core), chine+.31*(keel-chine)),
             (.96*core, chine+.68*(keel-chine)), (.66*core, chine+.91*(keel-chine)),
             (.33*core, chine+.99*(keel-chine)), (.029*core, keel), (0, keel)]
    side = upper + lower
    return [(x, y, z) for z, y in side] + [(x, y, -z) for z, y in reversed(side[1:-1])]


def body(mesh):
    # Integrate seams and flush doors into the skin itself. This keeps their
    # depth stable at the flyby's viewing distance.
    nose_door = (4.79, 7.65)
    dorsal_hatch = (4.21, 5.14)
    joints = (-12.8, -9.2, -5.30, .10, 3.12, 9.60, 11.45, 13.46)
    cuts = {row[0] for row in BODY}
    for x in (*joints, *nose_door, *dorsal_hatch):
        cuts.update((x, x + .042))
    positions = sorted(cuts)
    rings = [body_section((x, *interpolate(BODY, x))) for x in positions]
    for x, aft, fore in zip(positions, rings, rings[1:]):
        for i in range(len(aft)):
            j = (i+1) % len(aft)
            band = min(i, len(aft)-1-i)
            color = BELLY if band >= 8 else CHINE if band in (4, 5, 6) else SKIN
            if x in joints and (4 <= band <= 6 or 9 <= band <= 12):
                color = "#30353d" if band < 7 else "#25292f"
            if dorsal_hatch[0] <= x <= dorsal_hatch[1] and band == 0:
                color = "#85785f" if x in dorsal_hatch else "#44494b"
            if nose_door[0] <= x <= nose_door[1] and band >= 11:
                color = SEAM if x in nose_door or band == 13 else "#363a40"
            mesh.face([aft[i], aft[j], fore[j], fore[i]], color, smooth=band != 6)
    mesh.face(rings[0][::-1], BELLY)
    mesh.face(rings[-1], FRAME)


# Separation between the forward cockpit glazing and the small rear side
# windows stays legible from either side. The roof is opaque above both seats.
CABIN = [
    # x, shoulder half-width, crown, shoulder elevation
    (5.65, .26, .968, .90), (6.47, .49, 1.18, .84), (7.35, .58, 1.47, .82),
    (8.12, .585, 1.51, .83), (8.76, .55, 1.43, .84), (9.05, .53, 1.20, .84),
    (9.28, .55, 1.26, .80), (9.97, .55, 1.28, .77), (10.30, .52, 1.24, .75),
    (10.92, .42, .923, .716), (11.31, .30, .745, .665),
]


def inset_pane(mesh, polygon, glass):
    center = tuple(sum(p[i] for p in polygon) / len(polygon) for i in range(3))
    inner = [tuple(k + (c-k)*.115 for k, c in zip(pt, center)) for pt in polygon]
    for i, a in enumerate(polygon):
        j = (i+1) % len(polygon)
        mesh.face([a, polygon[j], inner[j], inner[i]], FRAME)
    mesh.face(inner, glass, finish=.93)


def cabin(mesh):
    last = None
    for index, (x, width, top, base) in enumerate(CABIN):
        # The windshield is split at the narrow central ridge.
        ring = [(x, base+(top-base)*h, width*s) for s, h in
                ((-1.18, -.23), (-1, .09), (-.79, .59), (-.38, .94),
                 (0, 1), (.38, .94), (.79, .59), (1, .09), (1.18, -.23))]
        if last:
            for i in range(len(ring)-1):
                quad = [last[i], last[i+1], ring[i+1], ring[i]]
                side = min(i, len(ring)-2-i)
                rear_light = index == 4 and side == 1
                side_light = index in (7, 8) and side in (1, 2)
                windshield = index == 9 and side in (2, 3)
                if rear_light or side_light or windshield:
                    inset_pane(mesh, quad, "#435661" if windshield else GLASS)
                else:
                    mesh.face(quad, "#31363d" if index in (3, 6) else SKIN)
        last = ring


# Span, leading x, trailing x. The leading edge resumes aft of each nacelle.
WING = [
    (.60, 1.16, -14.83), (1.85, .11, -14.77), (3.42, -2.47, -14.38),
    (4.24, -4.06, -13.60), (5.17, -7.84, -13.34), (7.98, -11.79, -13.04),
    (8.31, -12.04, -12.86), (8.47, -12.29, -12.54),
]
CHORD = (0, .025, .09, .17, .24, .31, .316, .53, .536, .68, .77, .783, .96, 1)


def wing_point(span, chord, upper, ripple=0.0):
    lead, tail = interpolate(WING, span)
    x = lead+(tail-lead)*chord
    taper = min(1, (8.49-span)/.55)
    thickness = (.020 + .17*sin(pi*chord)**.82) * taper
    y = .066 - .02*(span/8.47)**2 + (thickness if upper else -thickness)
    if .17 <= chord <= .68:
        y += ripple * (1 if upper else -.45)
    return x, y, span


def wing(mesh, sign):
    spans = {row[0]: 0 for row in WING}
    # Shallow formed wing skins. Stop before the hinge and the leading edge.
    for start, end in ((1.97, 3.29), (5.29, 7.89)):
        z = start
        while z+.10 < end:
            spans.update({z: 0, z+.04: .021, z+.097: 0})
            z += .16
    for z in (1.91, 1.94, 2.75, 2.78):
        spans[z] = 0
    grid = sorted(spans)
    for upper in (True, False):
        def point(z, chord):
            x, y, _ = wing_point(z, chord, upper, spans[z])
            return x, y, sign*z
        for a, b in zip(grid, grid[1:]):
            for t, u in zip(CHORD, CHORD[1:]):
                quad = [point(a,t), point(a,u), point(b,u), point(b,t)]
                color = (CHINE if upper else BELLY) if t < .09 else (SKIN if upper else "#30353b")
                if t == .77:
                    color = SEAM
                elif t >= .783:
                    color = "#363b42" if upper else "#2e3339"
                if not upper and 1.91 <= a < 2.78 and .31 <= t < .536:
                    edge = a < 1.94 or a >= 2.75 or t in (.31, .53)
                    color = "#23272d" if edge else "#3b3f45"
                mesh.face(quad if (sign > 0) == upper else quad[::-1], color,
                          smooth=t < .77 or t >= .783)
    def edge(z, t, upper):
        x, y, _ = wing_point(z, t, upper)
        return x, y, sign*z
    for t in (0, 1):
        for a, b in zip(grid, grid[1:]):
            quad = [edge(a,t,False), edge(b,t,False), edge(b,t,True), edge(a,t,True)]
            mesh.face(quad if (sign > 0) == (t == 1) else quad[::-1], CHINE)
    for t, u in zip(CHORD, CHORD[1:]):
        z = grid[-1]
        quad = [edge(z,t,False), edge(z,t,True), edge(z,u,True), edge(z,u,False)]
        mesh.face(quad if sign > 0 else quad[::-1], CHINE)

    # Thin oxide red walkway boundaries on the flat inboard deck. Sample their
    # height on the wing so the lines follow the camber instead of floating.
    path = [(2.07,.12), (2.07,.84), (3.20,.84), (3.20,.12)]
    for (za, ta), (zb, tb) in zip(path, path[1:]):
        points = []
        for i in range(21):
            u = i/20
            z, t = za+(zb-za)*u, ta+(tb-ta)*u
            dz, dt = (.023, 0) if za == zb else (0, .0018)
            pair = []
            for side in (-1, 1):
                x, y, zz = wing_point(z+side*dz, t+side*dt, True)
                pair.append((x, y+.027, zz*sign))
            if points:
                quad = [*points, *reversed(pair)]
                # The direction changes at each corner.
                normal_y = ((quad[1][2]-quad[0][2])*(quad[2][0]-quad[0][0])
                            - (quad[1][0]-quad[0][0])*(quad[2][2]-quad[0][2]))
                mesh.face(quad if normal_y > 0 else quad[::-1], "#af6247")
            points = pair


def linear_rgb(color):
    rgb = [int(color[i:i+2], 16)/255 for i in (1, 3, 5)]
    return tuple(c/12.92 if c <= .04045 else ((c+.055)/1.055)**2.4 for c in rgb) + (1.,)


def build(output=OUTPUT):
    airframe = Airframe()
    body(airframe)
    cabin(airframe)
    for sign in (-1, 1):
        wing(airframe, sign)
    nacelles.build(airframe)
    data = bpy.data.meshes.new("BlackbirdSkin")
    data.from_pydata(airframe.vertices, [], airframe.faces)
    colors = data.color_attributes.new(name="Skin", type="BYTE_COLOR", domain="CORNER")
    uv = data.uv_layers.new(name="Finish")
    palette = {}
    for poly, (color, smooth, finish) in zip(data.polygons, airframe.appearance):
        if color not in palette:
            palette[color] = linear_rgb(color)
        poly.use_smooth = smooth
        for loop in poly.loop_indices:
            colors.data[loop].color = palette[color]
            uv.data[loop].uv = (finish, 0.)
    obj = bpy.data.objects.new("Blackbird", data)
    bpy.context.collection.objects.link(obj)
    material = bpy.data.materials.new("Graphite and glazing")
    nodes = material.node_tree.nodes
    surface = nodes.get("Principled BSDF")
    surface.inputs["Roughness"].default_value = .66
    surface.inputs["Metallic"].default_value = .18
    paint = nodes.new("ShaderNodeVertexColor")
    paint.layer_name = colors.name
    material.node_tree.links.new(paint.outputs["Color"], surface.inputs["Base Color"])
    data.materials.append(material)
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    output = Path(output)
    output.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=str(output), export_format="GLB", use_selection=True,
                              export_vertex_color="ACTIVE", export_cameras=False,
                              export_animations=False, export_yup=True)
    print(f"Blackbird exported to {output}")


if __name__ == "__main__":
    build()
