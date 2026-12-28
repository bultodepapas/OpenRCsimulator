"""Generate the original OpenRC Club deep V. See README.md for units and rig."""
import sys
from math import cos, radians, sin, tan, tau
from pathlib import Path

import bmesh
import bpy
from mathutils import Vector

bpy.ops.wm.read_factory_settings(use_empty=True)
OUT = Path(__file__).resolve().parents[2] / "app/assets/vehicles/boat/boat.glb"
palette = {}
for name, rgb, metallic, roughness in (
    ("Signal vermilion", "ff4319", .12, .24),
    ("Porcelain", "f8faf6", .1, .27),
    ("Petrol", "08223a", .3, .24),
    ("Sea glass", "01d7cf", .18, .20),
    ("Smoked polycarbonate", "183c55", .40, .145),
    ("Brushed steel", "abaeb4", .82, .26),
):
    mat = bpy.data.materials.new(name)
    mat.diffuse_color = [pow(c/255, 2.2) for c in bytes.fromhex(rgb)] + [1]
    mat.metallic = metallic
    mat.roughness = roughness
    shader = mat.node_tree.nodes["Principled BSDF"]
    shader.inputs["Base Color"].default_value = mat.diffuse_color
    shader.inputs["Metallic"].default_value = metallic
    shader.inputs["Roughness"].default_value = roughness
    palette[name] = mat
RED, WHITE, NAVY, AQUA, GLASS, METAL = palette


def anchor(name, loc=(0, 0, 0), data=None):
    ob = bpy.data.objects.new(name, data)
    ob.location = Vector(loc) * .001
    bpy.context.scene.collection.objects.link(ob)
    return ob


root = anchor("boat")


class Component:
    def __init__(self, name, pivot=(0, 0, 0)):
        self.name = name
        self.pivot = Vector(pivot)
        self.verts, self.faces, self.colors = [], [], []

    def loft(self, loops, color, cap=None):
        """Join closed rings. Allow different finishes around the circumference."""
        n = len(loops[0])
        cols = [color]*n if isinstance(color, str) else color
        assert len(cols) == n
        start = len(self.verts)
        for i, ring in enumerate(loops):
            assert len(ring) == n
            base = len(self.verts)
            self.verts.extend((Vector(v)-self.pivot)*.001 for v in ring)
            if i:
                for j in range(n):
                    a, b = base+j, base+(j+1)%n
                    self.faces.append((a-n, b-n, b, a))
                    self.colors.append(cols[j])
        self.faces.extend((list(range(start, start+n)), list(range(base, base+n))))
        self.colors.extend([cap or cols[0]]*2)

    def rod(self, a, b, radius, paint, count=12):
        axis = (Vector(b)-Vector(a)).normalized()
        u = axis.orthogonal().normalized()*radius
        v = axis.cross(u)
        angles = [tau*i/count for i in range(count)]
        self.loft([[Vector(p)+cos(t)*u+sin(t)*v for t in angles] for p in (a, b)], paint)

    def block(self, center, dims, paint):
        x, y, z = center
        w, l, h = (d/2 for d in dims)
        self.loft([[(x+u, y+v, z+k) for u, v in ((-w,-l),(w,-l),(w,l),(-w,l))]
                   for k in (-h,h)], paint)

    def boss(self, x, y, z, r, h, paint, count=16):
        """Turned fitting with a rolled rim on the exposed end."""
        rim = min(r*.21, h*.3)
        self.loft([[(x+radius*cos(tau*i/count), y+radius*sin(tau*i/count), z+dz)
                    for i in range(count)]
                   for radius, dz in [(r, 0), (r, h-rim), (r-rim, h)]], paint)

    def build(self, parent=root):
        mesh = bpy.data.meshes.new(self.name)
        mesh.from_pydata(self.verts, [], self.faces)
        assert not mesh.validate()
        mats = list(dict.fromkeys(self.colors))
        for color in mats:
            mesh.materials.append(palette[color])
        for face, color in zip(mesh.polygons, self.colors):
            face.material_index = mats.index(color)
        bm = bmesh.new()
        bm.from_mesh(mesh)
        bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
        assert all(e.is_manifold for e in bm.edges)
        assert bm.calc_volume(signed=True) > 0
        bmesh.ops.triangulate(bm, faces=list(bm.faces))
        assert all(f.calc_area()>1e-12 for f in bm.faces)
        for f in bm.faces:
            f.smooth = True
        for e in bm.edges:
            e.smooth = e.calc_face_angle() < radians(32)
        bm.to_mesh(mesh)
        bm.free()
        mesh.update()
        print(self.name, len(mesh.polygons), 'triangles')
        anchor(self.name, self.pivot, mesh).parent = parent


def section(t):
    # Same longitudinal law as app/physics/boat/model.gd. Close at a tiny flat stem.
    w = 67.5*(1-t**4)
    y = 460*t-147.2
    keel = 67*t**4-34
    chine = keel+w*tan(radians(18))
    deck = 36+6*t
    flank = deck-chine
    half = [(w, y, chine), (w, y, deck-.40*flank), (w, y, deck-.28*flank),
            (w, y, deck-.23*flank), (1.009*w, y, deck-4), (1.009*w, y, deck-2),
            (.97*w, y, deck)]
    # Sweep the dorsal stripes outward toward the transom.
    stripe = .27+.50*t*t
    half.extend([(w*f, y, deck) for f in (stripe+.12, stripe+.08, stripe, stripe-.04)])
    return [(0, y, keel)] + half + [(-x, y, z) for x, y, z in half[::-1]]


hull = Component("hull")
bands = [NAVY, RED, WHITE, AQUA, RED, NAVY, WHITE, RED, WHITE, NAVY, AQUA]
hull.loft([section(min(i/32, .9995)) for i in range(33)], bands+[RED]+bands[::-1], NAVY)

def deck(y):
    return 36 + 6*(y+147.2)/460


# Wide gasket, rolled shoulder and a narrow coloured sill around the removable lid.
hatch = Component("hatch")
sill = [(-104, 28), (-102, 36), (-94, 43), (-80, 46), (-52, 47),
        (10, 47), (60, 45), (111, 41), (146, 34), (164, 26), (169, 16), (171, 4)]


def flange(y, w):
    z = deck(y)
    half = [(w*f, y, z+h) for f, h in [(1, -.6), (1, 1.2), (.982, 2.3),
            (.948, 3.3), (.89, 4.0), (.82, 4.3)]]
    return half + [(-x, y, z) for x, y, z in half[::-1]]


trim = [NAVY, NAVY, AQUA, WHITE, RED]
hatch.loft([flange(*row) for row in sill], trim+[RED]+trim[::-1]+[NAVY], NAVY)


# Compound-curved screen. Sweep the two pillars forward as they meet the sill.
def bubble(y, width, height, sweep):
    half = [(width*x, y+sweep*(1-h), deck(y+sweep*(1-h))+3.7+height*h)
            for x, h in [(1, 0), (.998, .075), (.97, .15), (.91, .43),
                         (.82, .68), (.71, .835), (.58, .92), (.51, .95),
                         (.42, .975), (.23, .996)]]
    return half + [(-x, y, z) for x, y, z in half[::-1]]


roof = [(-84, 11, 1.4, 0), (-78, 20, 3, 0), (-60, 29, 7, 0),
        (-40, 33, 14, -5), (-17, 35, 24, -8), (-11, 35, 26, -8),
        (3, 35, 30, -2), (21, 34, 32, 5), (37, 34, 32, 10),
        (44, 34, 31.5, 12), (48, 34, 31, 12), (68, 33, 27, 10),
        (92, 31, 20, 7), (118, 29, 11, 4), (133, 25, 6, 1),
        (136, 24, 5, 1), (145, 18, 2.5, 0), (149, 9, 1.3, 0)]
rings = [bubble(*row) for row in roof]
start = len(hatch.colors)
hatch.loft(rings, RED)
for i in range(len(rings)-1):
    # A continuous shell avoids glass overlays and coincident window seams.
    sidewall = [NAVY, WHITE] + [RED]*7
    top = RED
    if 4 <= i <= 14:
        sidewall = [NAVY, AQUA] + [NAVY]*7
        top = NAVY
    if 5 <= i < 9:
        sidewall = [NAVY, AQUA, GLASS, GLASS, GLASS, NAVY, WHITE, RED, RED]
        top = RED
    elif 10 <= i < 14:
        sidewall = [NAVY, AQUA] + [GLASS]*7
        top = GLASS
    hatch.colors[start+i*20:start+(i+1)*20] = sidewall+[top]+sidewall[::-1]+[NAVY]


# Inlaid race panel. Local u increases to the viewer's right on each face.
def race_panel(origin, u, v, size, component=hull):
    normal = u.cross(v).normalized()
    def inset(points, depth, paint):
        component.loft([[origin + size*((x+.17*y)*u + y*v) + d*normal
                    for x, y in points] for d in (depth-.16, depth)], paint)

    inset([(-13, -8), (10, -8), (13, -5), (13, 8), (-10, 8), (-13, 5)], .13, NAVY)
    inset([(-10, 8), (13, 8), (13, 9), (-9, 9)], .13, AQUA)
    inset([(-9, 6), (-6, 6), (-8, -.6), (-4.6, -.6), (-4.6, 4), (-1.6, 4),
           (-1.6, -.6), (-.6, -.6), (-.6, -3), (-1.6, -3), (-1.6, -6),
           (-4.6, -6), (-4.6, -3), (-11, -3)], .27, WHITE)
    inset([(1, -4), (1, 4), (3, 6), (10, 6), (10, 3.6), (4, 3.6),
           (4, 1.4), (9, 1.4), (11, -.6), (11, -4), (9, -6), (3, -6)], .27, WHITE)
    inset([(4, -3.6), (8, -3.6), (8, -.9), (4, -.9)], .40, NAVY)


race_panel(Vector((0, 201, deck(201))), Vector((1, 0, 0)), Vector((0, 1, 6/460)), 1.48)
for side in (-1, 1):
    race_panel(Vector((side*67.5, -111, 2.8)), Vector((0, side, 0)), Vector((0, 0, 1)), 1.38)
    # Banks of rear-facing, lipped cooling louvres.
    x = side*53
    for y in (-91, -81, -71, -61):
        z = deck(y)
        hull.loft([[(x+w*f, y+dy, z+h) for f, h in
                    [(-1, -.45), (-1, .48*rise), (-.8, rise), (.8, rise), (1, .48*rise), (1, -.45)]]
                   for dy, w, rise in [(-3, 6, 3.2), (-1, 6, 3.2), (4.5, 5, .45)]],
                  [RED, WHITE, NAVY, WHITE, RED, RED], NAVY)
    for y in (-110, 88):
        z = deck(y)
        hull.boss(x, y, z-.45, 3.6, 1.3, NAVY)
        hull.boss(x, y, z+.7, 2.6, 1.3, METAL, 12)
        hull.boss(x, y, z+1.96, 1.15, .12, NAVY, 6)
    # Hinged trim tabs, backing plates, adjusters and mounting screws.
    x = side*47
    hull.block((x, -148, -1), (23, 2.2, 25), NAVY)
    hull.block((x, -155, -14), (26, 16, 1.4), METAL)
    hull.rod((x-13, -149, -13), (x+13, -149, -13), 1.7, METAL)
    for dx in (-8, 8):
        for z in (-8, 7):
            hull.rod((x+dx, -149, z), (x+dx, -150.5, z), 1.9, METAL, 6)
    hull.rod((x, -148, 7), (x, -160, -14), 1.4, METAL)
    hull.rod((x, -151, 1.75), (x, -156, -7), 2.1, AQUA, 8)
    hull.boss(x, -159, -14, 3, 2.6, METAL)
    # Waterline scuppers.
    hull.rod((side*27, -147, -1), (side*27, -151, -1), 4.2, METAL)
    hull.rod((side*27, -150, -1), (side*27, -151.2, -1), 2.9, NAVY)

    # A swept stripe above the hardware keeps the transom visible from chase.
    for z, h, paint in [(20, 2, AQUA), (23, 5, WHITE)]:
        hull.loft([[(side*x, y, z+lift) for x, lift in
                    [(4, 0), (62, 3), (66, 3+h), (8, h)]]
                   for y in (-147.1, -147.45)], paint)

# Transom pickup with a short cooling line and a starboard discharge fitting.
for z in (-7, 12):
    hull.rod((-19, -147, z), (-19, -153, z), 3.4, METAL)
hull.rod((-19, -151, -31), (-19, -151, 0), 1.9, METAL)
hull.rod((-19, -151, -1), (-19, -156, 8), 2.2, AQUA)
hull.rod((-19, -156, 7), (-19, -152, 12), 2.2, AQUA)
hull.rod((66, -54, 8), (69, -54, 8), 4.8, METAL, 16)
hull.rod((68, -54, 8), (70, -54, 8), 3.2, NAVY, 16)
hull.rod((69, -54, 8), (71, -54, 8), 2.4, METAL, 16)
hull.rod((70, -54, 8), (71.1, -54, 8), 1.7, NAVY, 16)

# Quick-release latch and radio aerial with a flexible grommet.
hull.boss(0, -119, 36, 8, 2, NAVY)
hull.boss(0, -119, 37, 6.6, 3, METAL)
hull.block((0, -119, 41), (22, 4, 3), NAVY)
hull.boss(0, -119, 42, 2.2, 1.2, METAL, 6)
hull.boss(-37, -124, 36, 4.6, 3.4, NAVY)
hull.rod((-37,-124,37), (-37,-126,49), 2.6, METAL)
hull.rod((-37,-125,45), (-37,-134,104), 1.2, NAVY)
hull.rod((-37,-133,98), (-37,-135,106), 1.6, RED)

# The flex tube meets a straight prop shaft inside the strut.
hull.rod((0,-131,-25), (0,-166,-46), 3.7, METAL)
hull.block((0,-157,-20), (10,21,8), NAVY)
hull.block((0,-166,-33), (4,7,26), METAL)
hull.rod((0,-161,-46), (0,-173,-46), 4.2, METAL)
hull.rod((0,-172,-46), (0,-178,-46), 2.2, METAL)
hull.block((0,-148,1), (22,3,19), METAL)
hull.block((0,-176,2), (12,58,6), METAL)
hull.boss(0,-205,-6, 5.6, 14, NAVY)
hull.rod((0,-205,10), (0,-205,-34), 2.6, METAL)
for x in (-8, 8):
    for z in (-5, 7):
        hull.rod((x,-149,z), (x,-151,z), 1.8, NAVY, 6)

# Slender foil section and the moving head on the same steering axis.
rudder = Component("rudder_hinge", (0,-205,-46))
rudder.boss(0,-205,8, 4.5, 5, METAL)
rudder.block((9,-205,11), (18,5,3), METAL)
rudder.boss(17,-205,9, 3, 6, METAL)
rudder.loft([[(0,-202,z),(1.2,-203,z),(1.65,-207,z),(.4,-aft,z),
              (-.4,-aft,z),(-1.65,-207,z),(-1.2,-203,z)]
             for z,aft in ((-23,218),(-54,220),(-64,218),(-66,215))], METAL)
# The rod slides through the transom boot. The clevis follows the horn pin.
hull.rod((17,-146,16), (17,-152,16), 5, METAL)
for i in range(4):
    hull.rod((17,-151-i*2,16), (17,-153.6-i*2,16), 4.3-i*.5, NAVY)
link = Component("pushrod", (17,-205,16))
link.boss(17,-205,14.7, 3.5, 3.3, NAVY)
link.rod((17,-205,16), (17,-196,16), 2, NAVY)
link.rod((17,-197,16), (17,-135,16), 1.05, METAL)

# Rounded blade tips with decreasing pitch angle towards the tip.
prop = Component("propeller", (0,-180,-46))
prop.rod((0,-176,-46), (0,-186,-46), 3.4, METAL, 20)
prop.rod((0,-186,-46), (0,-189,-46), 2.7, METAL, 6)
for side in (-1, 1):
    blade = []
    for x, w, rake, pitch in [(2,1,0,.85),(4,2,.2,.81),(7,3,.6,.67),
                              (10,3.5,1.3,.54),(12,3,2.3,.44),(13.2,1.6,3,.39),(13.5,.4,3.3,.38)]:
        assert x*x + (rake+w)**2 <= 14**2
        blade.append([(side*x, -181+side*(k+dz*pitch), -46+side*(dz+rake))
                      for k,dz in [(0,-w),(.46,-w*.62),(.44,w*.38),(.12,w),
                                   (-.12,w),(-.36,w*.38),(-.28,-w*.62)]])
    prop.loft(blade, METAL)

for part in (hull, hatch, rudder, prop, link):
    part.build()
for name, loc in [('wake_port',(-65,-147,0)),('wake_starboard',(65,-147,0)),
                  ('camera_mount',(0,30,81)),('audio_motor',(0,-80,0)),
                  ('steering_boot',(17,-158,16))]:
    anchor(name, loc).parent = root

# Home-only pit stand. The two arches share the same rail and foot geometry,
# but each foam strip follows the local rise of the keel over its full depth.
stand = anchor("bench_cradle")
frame = Component("saddles")
stations = (-91, 110)
sole = -99
slope = tan(radians(18))


def bottom(y, x):
    return 67*((y+147.2)/460)**4 - 34 + abs(x)*slope


def arch(y):
    # Mill the opening from below. The rolled shoulders stay below the chine.
    k = bottom(y, 0)
    half = [(0, k-7), (61, k+61*slope-7), (66, k+61*slope-9),
            (67, k+61*slope-14), (58, -49), (58, -61), (71, -86),
            (71, -92), (46, -92), (35, -69), (29, -63), (21, -60)]
    profile = half + [(-x, z) for x, z in half[:0:-1]]
    frame.loft([[(x, y+dy, z) for x, z in profile] for dy in (-6, 6)], NAVY, RED)
    for side in (-1, 1):
        x = side*58
        # Capped foam with a contrasting backing strip and relief at the keel.
        for upper, lower, finish in [(-4, -8.5, AQUA), (.45, -4, NAVY)]:
            frame.loft([[(side*w, y+dy, bottom(y+dy, w)+offset)
                         for w, offset in [(3, lower), (61, lower), (61, upper-1),
                                           (60, upper), (4, upper), (3, upper-1)]]
                        for dy in (-9, 0, 9)], finish)
        # Flared shoe, separate tread and a named contact on the worktop.
        frame.block((x, y, -92), (30, 21, 4), WHITE)
        frame.loft([[(x+u*w, y+v*d, z) for u, v in
                     [(-1,-.7), (-.8,-1), (.8,-1), (1,-.7), (1,.7), (.8,1), (-.8,1), (-1,.7)]]
                    for z, w, d in [(sole, 15, 11), (-97, 16, 12), (-93, 16, 12)]], NAVY)
        name = "foot_" + ("bow" if y > 0 else "stern") + ("_port" if side < 0 else "_starboard")
        anchor(name, (x, y, sole)).parent = stand
        # Counterbored fasteners on the outside face of the arch.
        face = 1 if y > 0 else -1
        for z in (-54, -35):
            for a, b, r, color, count in [(5.8, 7, 7, NAVY, 16), (7, 8.7, 5, METAL, 16),
                                          (8.7, 8.85, 2.5, NAVY, 6)]:
                frame.rod((side*47, y+face*a, z), (side*47, y+face*b, z), r, color, count)


for station in stations:
    arch(station)

for side in (-1, 1):
    # Tubes with contrasting ferrules and a side number plate clamped over both.
    x = side*47
    rear, front = stations
    mid = (rear+front)/2
    for z in (-54, -35):
        frame.rod((x, rear+5, z), (x, front-5, z), 4.5, METAL, 16)
        for y, sign in [(rear, 1), (front, -1)]:
            frame.rod((x, y+sign*6, z), (x, y+sign*19, z), 6, NAVY)
            frame.rod((x, y+sign*14, z), (x, y+sign*17, z), 6.3, AQUA)
    def plate(profile, start, end, finish):
        frame.loft([[(side*depth, mid+side*u, -44.5+v) for u, v in profile]
                    for depth in (start, end)], finish)

    plate([(-54, -17), (40, -17), (54, 12), (54, 17), (-40, 17), (-54, -12)], 50, 54, NAVY)
    race_panel(Vector((side*54, mid, -44.5)), Vector((0, side, 0)), Vector((0, 0, 1)), 1.64, frame)
    for sign in (-1, 1):
        for u, color in [(26, AQUA), (34, RED)]:
            plate([(sign*(u+v), sign*h) for v, h in [(-4,-12), (1,-12), (10,12), (5,12)]],
                  53.9, 54.35, color)
frame.build(stand)

# Keep editable paint slots in the authoring file. Batch opaque enamel colours
# into a single vertex-painted surface per mesh for the simulator.
if "--blend" in sys.argv:
    # Keep the authoring copy outside the app import tree.
    authoring = Path(sys.argv[sys.argv.index("--blend")+1]).resolve()
    bpy.context.scene.unit_settings.length_unit = 'MILLIMETERS'
    for area in bpy.context.screen.areas:
        if area.type == 'VIEW_3D':
            view = area.spaces.active
            view.shading.color_type = 'MATERIAL'
            view.overlay.show_overlays = False
            view.clip_start = .001
            view.region_3d.view_distance = .84
            view.region_3d.view_location = (0, .04, .005)
            view.region_3d.view_rotation = Vector((.7, .46, .5)).to_track_quat('Z', 'Y')
    bpy.ops.wm.save_as_mainfile(filepath=str(authoring))
enamel = bpy.data.materials.new("Sprint enamel")
enamel.diffuse_color = (1, 1, 1, 1)
enamel.roughness = .24
enamel.metallic = .13
shader = enamel.node_tree.nodes["Principled BSDF"]
shader.inputs["Base Color"].default_value = (1, 1, 1, 1)
shader.inputs["Roughness"].default_value = enamel.roughness
shader.inputs["Metallic"].default_value = enamel.metallic
for ob in [*root.children, *stand.children]:
    if ob.type != 'MESH':
        continue
    mesh = ob.data
    slots = list(mesh.materials)
    paints = [mat for mat in slots if mat.name not in (GLASS, METAL)]
    if not paints:
        continue
    colors = mesh.color_attributes.new(name="Livery", type='BYTE_COLOR', domain='CORNER')
    new_slots = [enamel] + [mat for mat in slots if mat not in paints]
    indices = []
    for face in mesh.polygons:
        mat = slots[face.material_index]
        indices.append(0 if mat in paints else new_slots.index(mat))
        for i in face.loop_indices:
            colors.data[i].color = mat.diffuse_color if mat in paints else (1, 1, 1, 1)
    mesh.materials.clear()
    for mat in new_slots:
        mesh.materials.append(mat)
    for face, index in zip(mesh.polygons, indices):
        face.material_index = index

for group, path in [(root, OUT), (stand, OUT.with_name("cradle.glb"))]:
    bpy.ops.object.select_all(action='DESELECT')
    for ob in [group, *group.children]:
        ob.select_set(True)
    bpy.ops.export_scene.gltf(filepath=str(path), export_format='GLB', export_apply=True,
                              use_selection=True, export_yup=True, export_animations=False,
                              export_vertex_color='ACTIVE')
