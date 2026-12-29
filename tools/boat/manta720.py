"""Build the original Manta 720 tunnel racer. See README.md for scale and export."""
import json
import sys
from math import cos, pi, radians, sin, tau
from pathlib import Path

import bmesh
import bpy
from mathutils import Vector
from mathutils.bvhtree import BVHTree

if "--" not in sys.argv or sys.argv.index("--") + 2 != len(sys.argv):
    raise SystemExit("Pass a fresh output folder after --")
OUT = Path(sys.argv[-1]).resolve()
for filename in ("Manta720.blend", "Manta720.glb", "Manta720-stand.glb", "audit.json"):
    if (OUT / filename).exists():
        raise FileExistsError(OUT / filename)
OUT.mkdir(exist_ok=True, parents=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.unit_settings.system = 'METRIC'
scene.unit_settings.length_unit = 'MILLIMETERS'
scene.render.engine = 'CYCLES'
scene.cycles.samples = 32
scene.cycles.use_denoising = True
scene.view_settings.look = 'AgX - Medium High Contrast'
scene.render.resolution_x = 1920
scene.render.resolution_y = 1200
scene.render.resolution_percentage = 100
bpy.context.preferences.filepaths.save_version = 0


def finish(name, code, metal, rough, coat=0.0):
    mat = bpy.data.materials.new(name)
    mat.use_backface_culling = True
    color = [(v / 255.0) ** 2.2 for v in bytes.fromhex(code)] + [1.0]
    mat.diffuse_color = color
    mat.metallic, mat.roughness = metal, rough
    bsdf = mat.node_tree.nodes["Principled BSDF"]
    for key, value in [("Base Color", color), ("Metallic", metal), ("Roughness", rough),
                       ("Coat Weight", coat), ("Coat Roughness", .15)]:
        bsdf.inputs[key].default_value = value
    return mat


iris = finish("01 • Ultraviolet pearl", "5011ac", .38, .24, .48)
ink = finish("02 • Night violet", "20113f", .28, .25, .35)
lime = finish("03 • Citron", "caff00", .07, .25, .35)
ice = finish("04 • Ice blue", "35eadc", .18, .23, .28)
snow = finish("05 • Ceramic white", "f5f8fb", .16, .24, .30)
glass = finish("06 • Iridium shield", "0b324d", .56, .105, .9)
alloy = finish("07 • Machined aluminium", "c6d3dc", .87, .22)
carbon = finish("08 • Carbon composite", "202331", .32, .34)
rubber = finish("09 • Elastomer", "10121a", 0, .46)
bronze = finish("10 • Propeller bronze", "e4a852", .84, .21)
red = finish("11 • Safety red", "ff3b28", .18, .22)


def anchor(name, pos=(0, 0, 0), parent=None):
    ob = bpy.data.objects.new(name, None)
    scene.collection.objects.link(ob)
    ob.empty_display_type = 'PLAIN_AXES'
    ob.empty_display_size = .023
    ob.parent = parent
    ob.location = Vector(pos) * .001 - offset(parent)
    return ob


def offset(ob):
    return ob.location + offset(ob.parent) if ob else Vector((0, 0, 0))


boat = anchor("boat")
boat["design"] = "MANTA 720   /   TUNNEL SERIES   /   72"
boat["forward"] = "+Y"
boat["units"] = "metres"


class Part:
    """Closed solids in design coordinates, kept editable as separate subsystems."""
    def __init__(self, name, parent=boat):
        self.name, self.parent = name, parent
        self.points, self.faces, self.colors = [], [], []

    def loft(self, rings, color, end=None):
        rings = list(rings)
        n = len(rings[0])
        start = len(self.points)
        for i, ring in enumerate(rings):
            assert len(ring) == n
            base = len(self.points)
            self.points.extend(ring)
            if i:
                for j in range(n):
                    a, b = base + j, base + (j + 1) % n
                    self.faces.append((a - n, b - n, b, a))
                    self.colors.append(color(i, j) if callable(color) else color)
        self.faces.extend([list(range(start, start+n)), list(range(base, base+n))])
        self.colors.extend([end or self.colors[-1]] * 2)

    def rod(self, a, b, radius, color, segments=12, tip=None):
        axis = (Vector(b) - Vector(a)).normalized()
        u = axis.orthogonal().normalized()
        v = axis.cross(u)
        circle = [u*cos(tau*i/segments) + v*sin(tau*i/segments) for i in range(segments)]
        self.loft([[Vector(p) + r*d for d in circle] for p, r in [(a, radius), (b, tip or radius)]], color)

    def hose(self, points, radius, color):
        a, b, c, d = map(Vector, points)
        rings = []
        for i in range(21):
            t, u = i / 20, 1 - i / 20
            p = a*u**3 + 3*b*u*u*t + 3*c*u*t*t + d*t**3
            axis = ((b-a)*u*u + 2*(c-b)*u*t + (d-c)*t*t).normalized()
            x = (axis.orthogonal() if not i else x - axis*x.dot(axis)).normalized()
            y = axis.cross(x)
            rings.append([p + radius*(x*cos(j*tau/10) + y*sin(j*tau/10)) for j in range(10)])
        self.loft(rings, color)

    def box(self, centre, size, color, chamfer=0):
        x, y, z = centre
        a, b, c = (d / 2 for d in size)
        r = min(chamfer, a*.85, b*.85)
        outline = [(-a, -b+r), (-a+r, -b), (a-r, -b), (a, -b+r),
                   (a, b-r), (a-r, b), (-a+r, b), (-a, b-r)] if r else [(-a, -b), (a, -b), (a, b), (-a, b)]
        self.loft([[(x+i, y+j, z+k) for i, j in outline] for k in (-c, c)], color)

    def screw(self, x, y, z, r=2.8):
        self.rod((x,y,z-2), (x,y,z+.5), r, rubber)
        self.rod((x,y,z+.4), (x,y,z+1.35), r*.88, alloy, 12, r*.70)
        self.rod((x,y,z+1.3), (x,y,z+1.44), r*.39, carbon, 6)

    def build(self, sharp=36):
        mesh = bpy.data.meshes.new(self.name)
        local = offset(self.parent)
        mesh.from_pydata([Vector(p)*.001 - local for p in self.points], [], self.faces)
        assert not mesh.validate(), self.name
        mats = list(dict.fromkeys(self.colors))
        for mat in mats:
            mesh.materials.append(mat)
        for f, mat in zip(mesh.polygons, self.colors):
            f.material_index = mats.index(mat)
        bm = bmesh.new()
        bm.from_mesh(mesh)
        bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
        assert all(e.is_manifold and e.is_contiguous for e in bm.edges), self.name
        bmesh.ops.triangulate(bm, faces=list(bm.faces))
        assert all(f.calc_area() > 1e-13 for f in bm.faces), self.name
        for f in bm.faces:
            f.smooth = True
        for e in bm.edges:
            e.smooth = e.calc_face_angle() < radians(sharp)
        assert bm.calc_volume(signed=True) > 0
        bm.to_mesh(mesh)
        bm.free()
        mesh.update()
        ob = bpy.data.objects.new(self.name, mesh)
        scene.collection.objects.link(ob)
        ob.parent = self.parent
        return ob


def curve(rows, y):
    """Cubic station interpolation, with shared slopes at section boundaries."""
    i = next((k for k in range(1, len(rows)) if y <= rows[k][0]), len(rows)-1)
    a, b = rows[i-1], rows[i]
    before, after = rows[max(i-2, 0)], rows[min(i+1, len(rows)-1)]
    h = b[0] - a[0]
    t = (y-a[0])/h
    for j in range(1, len(a)):
        m = h*(b[j]-before[j])/(b[0]-before[0])
        n = h*(after[j]-a[j])/(after[0]-a[0])
        yield a[j] + (b[j]-a[j])*t*t*(3-2*t) + t*(1-t)*(m*(1-t)-n*t)


def stations(rows, count=4):
    return [a[0]+i*(b[0]-a[0])/count for a, b in zip(rows, rows[1:]) for i in range(count)] + [rows[-1][0]]


# Station, centreline offset, half-beam, shoe and sheer heights in mm.
SPONSON = [(-270,128,31,-42,24), (-200,129,36,-42,30), (-70,131,43,-42,36),
           (75,134,45,-42,39), (178,137,43,-41,39), (265,141,36,-35,38),
           (341,145,26,-19,36), (410,147,13,4,33), (440,147,6,18,31), (450,147,2,26,30)]


def shoulder(y, s):
    c, w, lo, hi = curve(SPONSON, y)
    # A narrow belt stays above the spray rail. The livery wraps the knuckle.
    edge = .20 + .36*sin(y*.013) - .001*y
    coords = [(-.66,0), (.34,0), (.79,.155), (.84,.185), (.81,.218), (1,.70),
              (1,.74), (.995,.78), (.95,.81), (.84,.91), (.68,.98), (.56,1),
              (edge*.55+.065,1), (edge*.55,1), (-.53,1), (-.68,.98), (-.87,.85),
              (-1,.59), (-1,.50), (-.88,.14)]
    return [(s*(c+w*x), y, lo+(hi-lo)*z) for x,z in coords]


def floats(s):
    obj = Part('sponson_R' if s > 0 else 'sponson_L')
    ys = stations(SPONSON, 6)
    def paint(i, j):
        y = (ys[i] + ys[i-1])*.5
        if j in (0,1,2,3,18,19):
            return carbon if j in (0,2) else ink
        if j == 5:
            return ice
        if j == 6:
            return rubber
        if y > 341:
            return lime
        if y > 328:
            return ink
        if y > 313:
            return snow
        if j == 12:
            return ice
        if -62 < y < -42 and j in (9,10,11,12,13,14):
            return ink
        if -19 < y < 8 and j in (9,10,11,12,13,14):
            return snow
        if j in (10,11) or (j == 9 and y > -110):
            return lime
        if j == 4:
            return ink
        return iris
    obj.loft([shoulder(y, s) for y in ys], paint, ink)
    obj.build(24)


for side in (-1, 1):
    floats(side)

# The tunnel roof spans the inside shoulders. Its leading edge bows back
# between the floats, leaving the individual bows visible from overhead.
bridge = Part("hull")
rings = []
for i in range(-24, 25):
    t = i/24
    nose = 213+86*t*t
    aft = -244+12*t*t
    coords = [(0,1), (.018,7), (.1,10), (.44,11), (.74,10), (.90,7),
              (.955,4), (.99,-2), (1,-7), (.98,-10), (.84,-7), (.35,-6), (0,-13)]
    rings.append([(120*t, aft+(nose-aft)*u, 14+z-11*t*t) for u,z in coords])
bridge.loft(rings, lambda i,j: (lime if j in (6,7) else carbon if j >= 8 else
                               ink if abs(i-24.5)>17 else iris), ink)
bridge.build()


def blister(obj, rows, skin, base):
    """Rounded spine, built upward from a wider seal flange."""
    rings = []
    for y in stations(rows):
        w, z, h = curve(rows,y)
        rings.append([(-w*.94, y, z-4), (w*.94,y,z-4)] +
                     [(w*cos(pi*i/20), y, z+h*sin(pi*i/20)**.84) for i in range(21)])
    obj.loft(rings, skin, base)


pod = Part("centre_pod")
nose_rows = [(-239,36,17,13),(-164,47,18,27),(-70,59,18,34),(18,63,19,35),
              (117,55,18,31),(205,40,12,25),(253,23,12,19),(278,4,17,8)]
blister(pod, nose_rows,
        lambda i,j: ink if j in [0,1,22] else lime if j in [2,21] else iris, ink)
pod.build()
shield = Part("canopy")
blister(shield,[(-135,11,43,5),(-108,31,42,19),(-51,44,41,42),(4,48,40,52),
                (56,46,39,47),(104,41,37,35),(154,32,35,17),(188,17,32,6),(195,5,32,3)],
        lambda i,j: rubber if j in (0,1,2,21,22) else ice if j in (3,20) else
        iris if i <= 8 else lime if i == 9 else carbon if i in (10,16) else glass, carbon)
shield.build()

# Twin fin supports and an inverted foil leave the motor accessible from aft.
for side in (-1,1):
    fin = Part("fin_R" if side>0 else "fin_L")
    rows_fin = [(20,-245,-75,105,7),(53,-252,-118,108,5.5),(100,-264,-166,113,4),
            (131,-273,-203,117,3),(140,-273,-224,118,2.4)]
    levels = stations(rows_fin, 4)
    rings = []
    for z in levels:
        tail, lead, x, w = curve(rows_fin,z)
        rings.append([(side*(x+w*u), tail+(lead-tail)*v, z) for u,v in
                      [(-.26,0),(.26,0),(.9,.53),(1,.79),(.66,.95),(0,1),(-.66,.95),(-1,.79),(-.90,.53)]])
    fin.loft(rings, lambda i,j: lime if levels[i]>131 or j in (4,5) else ice if i==10 else
             ink if i<5 else iris, lime)
    fin.build()
wing = Part("rear_wing")
foil = [(-276,116),(-270,119),(-246,120),(-210,120),(-202,118),(-202,115),
        (-211,112),(-235,110),(-257,111)]
wing.loft([[(x,y,z) for y,z in foil] for x in [-122,-102,-98,-94,94,98,102,122]],
          lambda i,j: lime if j in [0,1,4] else ice if i == 2 or i == 6 else carbon if j>4 else ink, carbon)
wing.build(20)


# An RC outboard turns as one unit. Its shaft spins in local Y below the shoe.
tiller = anchor("rudder_hinge", (0,-284,6), boat)
shaft = anchor("propeller", (0,-367,-52), tiller)
jack = Part("transom")
jack.box((0,-246,7),(99,8,35),carbon,3)
for s in (-1,1):
    jack.box((s*24,-259,6),(12,30,35),alloy,3)
    jack.box((s*16,-271,7),(15,21,14),carbon,2)
    jack.rod((s*24,-265,21),(s*24,-265,26),4.5,alloy)
    jack.screw(s*24,-265,26)
    for z in [-3,16]:
        jack.rod((s*39,-248,z),(s*39,-253,z),3.3,alloy,8)
        jack.rod((s*39,-252,z),(s*39,-253.3,z),1.6,ink,6)
    # Turnbuckles, split link and servo boots.
    jack.box((s*47,-232,21),(17,23,12),rubber,4)
    jack.rod((s*47,-234,24),(s*47,-253,24),5,carbon)
    jack.rod((s*47,-247,24),(s*45,-289,24),1.7,alloy)
    jack.rod((s*47,-252,24),(s*46,-265,24),3.1,bronze,6)
    jack.rod((s*45,-280,24),(s*45,-292,24),3.2,rubber)
jack.rod((0,-284,-14),(0,-284,26),11,alloy,24)
jack.build()

leg = Part("lower_unit", tiller)
leg.box((0,-288,18),(100,13,6),carbon,3)
for s in [-1,1]:
    leg.rod((s*45,-288,18),(s*45,-288,26),3.4,alloy)
    leg.screw(s*45,-288,26,3.2)
leg.box((0,-299,3),(22,33,19),carbon,4)
leg.rod((0,-284,-8),(0,-284,12),12,ink,20)
leg.rod((0,-321,-16),(0,-321,37),16,alloy,24)
for z in [0,9,18]:
    leg.rod((0,-321,z),(0,-321,z+5),19,carbon,24)
leg.loft([[(u*w, y+v*l, z) for u,v in [(0,1),(.68,.84),(1,.55),(.86,.29),(.24,0),
                                          (-.24,0),(-.86,.29),(-1,.55),(-.68,.84)]]
          for z,w,y,l in [(-86,1.1,-348,12),(-78,2,-350,26),(-53,3,-349,42),
                          (-38,6,-345,41),(-8,12,-340,37),(3,14,-337,32)]], ink)
leg.box((0,-330,-24),(55,62,3),carbon,8)
leg.rod((0,-287,-52),(0,-316,-52),1.0,alloy,20,9)
leg.rod((0,-315.5,-52),(0,-351,-52),9,carbon,20,7.8)
leg.rod((0,-350,-52),(0,-367,-52),4,alloy,16)
leg.build()
prop = Part("bronze_cleaver", shaft)
prop.rod((0,-357,-52),(0,-378,-52),6.4,bronze,24,5.3)
prop.rod((0,-377,-52),(0,-382,-52),4.6,alloy,6)
prop.rod((0,-381,-52),(0,-384,-52),2.5,ink,12)
for i in range(3):
    rings = []
    for r, sweep, chord, pitch in [(4,0,4,4),(9,.10,7,5),(15,.26,9,6.4),(20,.49,7,5.8),(22,.61,3.6,3.7)]:
        a = tau*i/3+sweep
        rings.append([(r*cos(a)-sin(a)*chord*cos(t), -367+pitch*cos(t)+.76*sin(t),
                       -52+r*sin(a)+cos(a)*chord*cos(t)) for t in [tau*j/12 for j in range(12)]])
    prop.loft(rings,bronze)
prop.build(45)

motor = Part("brushless_cowl", tiller)
cowl = [(20,22,30,-322),(26,30,37,-323),(33,34,41,-324),(40,34,42,-324),
        (43,34,42,-324),(70,33,40,-323),(76,32,38,-322),(82,28,33,-321),(85,19,24,-321),(86,9,14,-321)]
def oval(x):
    return (1 if x>=0 else -1) * abs(x)**.64
motor.loft([[(w*oval(cos(t)),cy+l*oval(sin(t)),z) for t in [tau*i/32 for i in range(32)]]
            for z,w,l,cy in cowl],
           lambda i,j:[ink,carbon,ink,lime,ice,iris,ink,carbon,carbon,carbon][i],carbon)
motor.box((0,-362,59),(38,8,21),rubber,3)
for z in range(52,69,5):
    motor.box((0,-366,z),(33,3,2),alloy,1)
motor.box((0,-360,34),(18,14,8),red,2)
motor.build()
plumbing = Part("cooling_and_ESC")
for s in (-1,1):
    for y,z in [(-181,45),(-301,66)]:
        x = s*(27 if y==-181 else 28)
        plumbing.rod((x,y,z-18),(x,y,z),4.6,alloy,12)
        plumbing.rod((x,y,z-2),(x,y,z+3),3.3,bronze,8)
    plumbing.hose([(s*27,-181,45),(s*48,-197,102),(s*54,-289,84),(s*28,-301,68)],2.7,ice if s==-1 else lime)
    plumbing.hose([(s*19,-209,34),(s*27,-222,62),(s*12,-271,56),(s*9,-292,48)],4,rubber)
plumbing.build()

# Terminating strakes, trim plates and bolt-on cooling pickups.
for s in (-1,1):
    trim = Part('trim_R' if s>0 else 'trim_L')
    x=s*128
    trim.box((x,-270,-17),(40,5,31),carbon,2)
    trim.box((x,-283,-32),(38,32,2.1),alloy,3)
    trim.rod((x-21,-273,-30),(x+21,-273,-30),2.3,alloy)
    for dx in [-12,12]:
        trim.rod((x+dx,-270,-7),(x+dx,-295,-31),1.6,alloy,10)
        trim.rod((x+dx,-272,-8),(x+dx,-281,-17),3,bronze,6)
        trim.rod((x+dx,-269,-7),(x+dx,-275,-7),3.3,alloy,8)
    trim.box((x,-269,9),(30,4,9),rubber,2)
    trim.box((x,-271,9),(24,3,5),red,1)
    trim.build()

# Recessed intakes flanking the pod and split service hatches.
for s in (-1,1):
    scoop = Part('duct_R' if s>0 else 'duct_L')
    rows = [(-157,10,32),(-128,15,37),(-43,16,51),(-20,15,54),(-16,14,51)]
    rings = []
    for y in stations(rows,3):
        w,h = curve(rows,y)
        rings.append([(s*(77+w*u), y, 16+(h-16)*v)
                      for u,v in [(-1,0),(1,0),(1,.79),(.72,1),(-.72,1),(-1,.79)]])
    scoop.loft(rings,lambda i,j: iris if i<10 else lime,ink)
    scoop.box((s*77,-16,36),(22,3,22),rubber,1)
    for z in [29,34,39,44]:
        scoop.box((s*77,-14.4,z),(21,2,1.5),carbon)
    scoop.box((s*77,58,21.3),(24,93,3.6),ink,5)
    for i in range(7):
        y = 22+12*i
        scoop.loft([[(s*77+u,y+v,zz) for v,zz in [(-4,21),(5,22),(5,23),(-4,28)]]
                    for u in [-10,10]], carbon)
    scoop.build(24)
    hatch = Part("deck_R" if s>0 else "deck_L")
    for y in [-217,-143,-80,-25,38,98,154,280]:
        x, w, _, hi = curve(SPONSON,y)
        for dx in (-.39,.41):
            hatch.screw(s*(x+dx*w),y,hi,2.5)
    for y in (-213,-148):
        x,w,_,hi=curve(SPONSON,y)
        hatch.rod((s*x,y,hi-3),(s*x,y,hi+1),8,ink,24)
        hatch.rod((s*x,y,hi+.8),(s*x,y,hi+1.7),6.6,alloy,24)
        hatch.box((s*x,y,hi+2.2),(3,12,1.6),carbon,1)
    for y in (-122,-110,-98,-86):
        x,w,_,hi=curve(SPONSON,y)
        hatch.box((s*x,y,hi),(22,8,2.6),ink,2)
        hatch.box((s*x,y-2,hi+1),(21,3,2.8),carbon,1)
    hatch.build(27)
rx = Part("receiver")
rx.rod((-82,-192,11),(-82,-192,34),6,carbon,16)
rx.rod((-82,-192,32),(-82,-192,39),4.8,alloy)
rx.rod((-82,-192,36),(-84,-207,135),1.45,rubber)
rx.rod((-84,-206,127),(-84,-208,141),1.8,lime)
rx.build()




# Original cut-vinyl alphabet. Each colour is carried by an inset solid,
# allowing the markings to follow the loft without texture dependencies.
GLYPHS = {
    '7': [(0,10),(8,10),(8,7.8),(4,0),(.7,0),(4.9,7.6),(0,7.6)],
    '2': [(0,10),(6.5,10),(8,8.5),(8,5.5),(6.7,4),(2.7,3),(2.7,2.3),(8,2.3),
          (8,0),(0,0),(0,4),(1.2,5.1),(5.3,6.1),(5.3,7.6),(0,7.6)],
    'M': [(0,0),(0,10),(2.3,10),(4,6),(5.7,10),(8,10),(8,0),(5.8,0),(5.8,5.6),
          (4.35,2.8),(3.65,2.8),(2.2,5.6),(2.2,0)],
    'A': [(0,0),(0,8.4),(1.5,10),(6.5,10),(8,8.4),(8,0),(5.6,0),(5.6,7.6),
          (2.4,7.6),(2.4,5.1),(4.8,5.1),(4.8,2.9),(2.4,2.9),(2.4,0)],
    'N': [(0,0),(0,10),(2.1,10),(5.6,4.7),(5.6,10),(8,10),(8,0),(5.9,0),(2.4,5.3),(2.4,0)],
    'T': [(0,10),(8,10),(8,7.6),(5.2,7.6),(5.2,0),(2.8,0),(2.8,7.6),(0,7.6)],
}


def stamp(part, mapper, polygon, color, depth=.44, height=.45):
    part.loft([[mapper(u,v,h) for u,v in polygon] for h in [-depth,height]], color)


def label(part, mapper, text, unit, color, height=.55):
    step = 10*unit
    for i,ch in enumerate(text):
        polygon = [((i-len(text)*.5)*step + (x+1+.18*(z-5))*unit, (z-5)*unit)
                   for x,z in GLYPHS[ch]]
        stamp(part,mapper,polygon,color,.6,height)


for s in [-1,1]:
    vinyl = Part("graphics_R" if s>0 else "graphics_L")
    def topside(u,v,h):
        y = 217 + s*u
        x, _, _, top = curve(SPONSON,y)
        return (s*(x-v),y,top+h)
    plate = [(-46,-14),(-39,20),(37,20),(43,14),(36,-20),(-40,-20)]
    stamp(vinyl,topside,plate,ink,1,.65)
    label(vinyl,topside,"72",3.22,snow,1.04)
    for d in (0,1):
        stamp(vinyl,topside,[(46+8*d,16),(51+8*d,16),(44+8*d,-16),(39+8*d,-16)], ice if d==0 else ink)
    def sidewall(u,v,h):
        y = s*u
        x,w,lo,hi = curve(SPONSON,y)
        f = .46 + v/(hi-lo)
        return (s*(x+w*(.81+.19*(f-.218)/.482)+h),y,lo+f*(hi-lo))
    label(vinyl,sidewall,"MANTA",2.48,snow)
    for i in range(3):
        dy = -74-i*11
        stamp(vinyl,sidewall,[(dy-7,-12),(dy,-12),(dy+7,12),(dy,12)], [lime,ice,iris][i])
    for i in range(2):
        dy = 79 + i*12
        stamp(vinyl,sidewall,[(dy-8,-12),(dy,-12),(dy+10,12),(dy+2,12)], [ice,lime][i])
    def fin_side(u,v,h):
        z = v+78
        aft, front, x, w = curve(rows_fin,z)
        y = -213 + s*u
        frac = (y-aft)/(front-aft)
        return (s*(x+w*min(.26+1.21*frac,.9+.38*(frac-.53))+h),y,z)
    label(vinyl,fin_side,"72",3.4,lime,.95)
    # Recessed battery interlock with an alignment index.
    x,_,_,hi = curve(SPONSON,-44)
    vinyl.rod((s*x,-44,hi-3),(s*x,-44,hi+1.1),11,ink,24)
    vinyl.rod((s*x,-44,hi+1),(s*x,-44,hi+1.7),8,alloy,24)
    vinyl.rod((s*x,-44,hi+1.4),(s*x,-44,hi+2.2),5.1,carbon,12)
    vinyl.box((s*x,-44,hi+2.4),(2,8,.8),lime)
    vinyl.build(24)
logos = Part("team_marks")
label(logos, lambda u,v,h: (u,-227+v,120+h),"MANTA",2.7,snow)
for s in [-1,1]:
    stamp(logos,lambda u,v,h: (u,-227+v,120+h),[(s*77,-13),(s*87,-13),(s*93,13),(s*83,13)],lime)
    def motor_side(u,v,h):
        return (s*(33.45-.0022*u*u+h),-324+s*u,56+v)
    badge = Part('drive_badge_R' if s>0 else 'drive_badge_L',tiller)
    label(badge,motor_side,"72",1.72,snow,1)
    badge.build()
# Swept ray trim on the foredeck.
for s in [-1,1]:
    def foredeck(u,v,h):
        y = 214+v
        x = s*u
        w,z,cap = curve(nose_rows,y)
        return (x,y,z+cap*(1-(x/w)**2)**.42+h)
    stamp(logos,foredeck,[(2,-7),(8,1),(21,7),(5,-12),(2,-18)],lime,1.4,1.4)
    stamp(logos,foredeck,[(3,-3),(3,9),(8,14),(14,15)],ice,.9,1)
logos.build()


def geometry_check(objects, weld):
    # Check each closed shell, including the pieces within a single named part.
    bpy.context.view_layer.update()
    trees, names = [], []
    verts, triangles = 0, 0
    bounds = []
    for ob in objects:
        if ob.type != 'MESH':
            continue
        assert ob.matrix_world.determinant() > 0
        bm = bmesh.new()
        bm.from_mesh(ob.data)
        bm.transform(ob.matrix_world)
        if weld:
            bmesh.ops.remove_doubles(bm, verts=list(bm.verts), dist=.0000001)
        bad = [e for e in bm.edges if not e.is_manifold or not e.is_contiguous]
        assert not bad, (ob.name, len(bad))
        verts += len(bm.verts)
        triangles += len(bm.faces)
        bounds.extend(v.co.copy() for v in bm.verts)
        unseen = set(bm.faces)
        while unseen:
            first = unseen.pop()
            stack = [first]
            group = []
            while stack:
                face = stack.pop()
                group.append(face)
                for edge in face.edges:
                    for adj in edge.link_faces:
                        if adj in unseen:
                            stack.append(adj)
                            unseen.remove(adj)
            points = list({v for f in group for v in f.verts})
            ids = {v:i for i,v in enumerate(points)}
            faces = [[ids[v] for v in f.verts] for f in group]
            points = [v.co.copy() for v in points]
            origin = points[0]
            volume = sum((points[i]-origin).dot((points[j]-origin).cross(points[k]-origin)) for i,j,k in faces)/6
            assert volume > 0, (ob.name,volume)
            trees.append(BVHTree.FromPolygons(points,faces,all_triangles=True))
            names.append((ob.name, tuple(round(x*1000,1) for x in sum(points,Vector())/len(points))))
        bm.free()
    start = next(i for i,n in enumerate(names) if n[0] in ('hull','saddles'))
    todo = [start]
    loose = set(range(len(trees))) - {start}
    while todo:
        test = todo.pop()
        for i in list(loose):
            if trees[i].overlap(trees[test]):
                todo.append(i)
                loose.remove(i)
    dims = [round(1000*(max(p[i] for p in bounds)-min(p[i] for p in bounds)),2) for i in range(3)]
    assert not loose, [names[i] for i in loose]
    return dict(shells=len(trees), triangles=triangles, welded_vertices=verts, dimensions_mm=dims,
                unattached=[names[i] for i in loose])



# Pit fixture in its own collection, excluded from the vehicle export.
def pit_stand():
    cradle = anchor("cradle")
    beam = Part("saddles",cradle)
    for y in (-149,126):
        x, w, shoe, _ = curve(SPONSON,y)
        beam.box((0,y,-87),(304,21,12),carbon,5)
        for s in [-1,1]:
            px = s*(x-5)
            beam.box((px,y,-99),(55,43,10),rubber,8)
            beam.box((px,y,-93),(53,40,5),lime,7)
            beam.box((px,y,-84),(42,31,17),ink,4)
            for dx in [-11,11]:
                beam.rod((px+dx,y,-83),(px+dx,y,-54),4,alloy)
                beam.rod((px+dx,y,-79),(px+dx,y,-70),5.3,iris)
            beam.box((px,y,-56),(47,29,9),carbon,4)
            beam.box((px,y,shoe-5),(34,27,10.5),rubber,5)
            beam.box((px,y,-51),(43,27,3),lime,4)
            anchor(('foot_R' if s>0 else 'foot_L')+('_aft' if y<0 else '_fore'),(px,y,-104),cradle)
    beam.build()
    rails = Part("rails",cradle)
    for s in [-1,1]:
        for x in [85,113]:
            rails.rod((s*x,-152,-85),(s*x,129,-85),4,alloy)
        rails.box((s*109,-10,-84),(18,89,14),ink,4)
        rails.box((s*117,-10,-84),(3,54,9),iris,1)
        for y in [-38,18]:
            rails.box((s*119,y,-84),(2,4,9),lime)
    rails.build()
    members = [cradle] + list(cradle.children_recursive)
    group = bpy.data.collections.new("Pit stand")
    scene.collection.children.link(group)
    bpy.ops.object.select_all(action='DESELECT')
    for ob in members:
        scene.collection.objects.unlink(ob)
        group.objects.link(ob)
        ob.select_set(True)
    bpy.ops.export_scene.gltf(filepath=str(OUT/"Manta720-stand.glb"), export_format='GLB',
                              export_apply=True, export_animations=False, use_selection=True)
    return members


def studio():
    scene.world = bpy.data.worlds.new("Softbox")
    scene.world.color = (.46,.50,.65)
    def aim(ob, focus=(0,.035,.01)):
        ob.rotation_euler = (Vector(focus)-ob.location).to_track_quat('-Z','Y').to_euler()
    for name,pos,w,h,power,tint in [
        ("Bow softbox", (.2,.5,1.2),1.04,.49,13,(1,.92,.84)),
        ("Rim strip", (-.56,-.49,.34),1.1,.10,6,(.72,.83,1)),
        ("Stern softbox", (.57,-.75,.56),.72,.30,12,(.87,.88,1)),
        ("Vertical strip",(-.42,.57,.25),.18,.65,7,(.84,.98,1))]:
        bpy.ops.object.light_add(type='AREA',location=pos)
        ob = bpy.context.object
        ob.name = name
        ob.data.shape = 'RECTANGLE'
        ob.data.size, ob.data.size_y, ob.data.energy, ob.data.color = w,h,power,tint
        aim(ob)
    bpy.ops.mesh.primitive_plane_add(size=100, location=(0,0,-.104))
    floor = bpy.context.object
    floor.name = 'Studio plinth'
    floor.data.materials.append(finish('Graphite backdrop','384050',.18,.40))
    bpy.ops.object.camera_add(location=(1.03,.98,.70))
    cam = scene.camera = bpy.context.object
    cam.data.lens = 58
    cam.data.shift_x = .045
    cam.data.clip_start = .003
    aim(cam,(0,.064,.016))
    for ob in scene.objects:
        if ob.type in {'CAMERA','LIGHT'} or ob == floor:
            ob.hide_set(True)
    bpy.ops.object.select_all(action='DESELECT')
    bpy.context.view_layer.objects.active = boat
    for area in bpy.context.screen.areas:
        if area.type == 'VIEW_3D':
            view = area.spaces.active
            view.region_3d.view_distance = 1.15
            view.region_3d.view_location = Vector((0,.045,.023))
            view.region_3d.view_rotation = cam.rotation_euler.to_quaternion()
            view.clip_start = .001
            view.overlay.show_overlays = False
            view.shading.color_type = 'MATERIAL'
            view.shading.light = 'STUDIO'
            view.shading.show_cavity = True


report = {"source": geometry_check([boat]+list(boat.children_recursive), False)}
file = str(OUT/"Manta720.glb")
stand = pit_stand()
report["fixture"] = geometry_check(stand, False)
studio()
bpy.ops.wm.save_as_mainfile(filepath=str(OUT/"Manta720.blend"), compress=True)
# Keep named, editable pieces in the master. Batch only the export copy,
# with one static mesh per pivot to avoid paying for every material per part.
for group, main in [(boat, "hull"), (tiller, "lower_unit")]:
    bpy.ops.object.select_all(action='DESELECT')
    for ob in group.children:
        if ob.type == 'MESH':
            ob.select_set(True)
    bpy.context.view_layer.objects.active = bpy.data.objects[main]
    bpy.ops.object.join()
bpy.ops.object.select_all(action='DESELECT')
for ob in [boat]+list(boat.children_recursive):
    ob.select_set(True)
bpy.ops.export_scene.gltf(filepath=file, export_format='GLB', export_apply=True,
                          use_selection=True, export_animations=False)
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=file)
report["glb"] = geometry_check(bpy.context.scene.objects, True)
report["nodes"] = sorted(ob.name for ob in bpy.context.scene.objects)
assert {"boat","propeller","rudder_hinge","hull"}.issubset(report["nodes"])
assert bpy.data.objects["propeller"].parent == bpy.data.objects["rudder_hinge"]
report["surfaces"] = sum(len(m.materials) for m in bpy.data.meshes)
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=str(OUT/"Manta720-stand.glb"))
report["fixture_glb"] = geometry_check(bpy.context.scene.objects, True)
assert report["fixture_glb"] == report["fixture"]
assert report["glb"] == report["source"]
assert report["surfaces"] <= 24
print('AUDIT',report)
(OUT/"audit.json").write_text(json.dumps(report,indent=2)+"\n")
