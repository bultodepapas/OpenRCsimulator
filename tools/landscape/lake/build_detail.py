"""Generate original Club race marks, bank plants, leaf litter and fish.

Blender --background --factory-startup --python-exit-code 1 --python build_detail.py -- OUTPUT
All dimensions are estimates in metres. See detail-study.md for scale and references.
"""
import json
import math
import random
import sys
from pathlib import Path

import bmesh
import bpy
from mathutils import Vector

OUT = Path(sys.argv[sys.argv.index("--") + 1]).resolve()
OUT.mkdir(parents=True, exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
TAU = math.tau
rng = random.Random(221022)
report = {}


def rgb(value):
    return tuple(((v / 255 + .055) / 1.055)**2.4 if v > 10 else v / 3294.6
                 for v in bytes.fromhex(value)) + (1.0,)


class Part:
    def __init__(self):
        self.vertices, self.faces, self.colors = [], [], []

    def point(self, p, color):
        self.vertices.append(tuple(p))
        self.colors.append(rgb(color))
        return len(self.vertices) - 1

    def connect(self, a, b, loop=True):
        for i in range(0 if loop else 1, len(a)):
            self.faces.append((a[i-1], a[i], b[i], b[i-1]))

    def tube(self, path, radii, color, n=7):
        pts = [Vector(p) for p in path]
        for i, (p, r) in enumerate(zip(pts, radii, strict=True)):
            direction = (pts[min(i+1, len(pts)-1)] - pts[max(0, i-1)]).normalized()
            reference = Vector((0, 1, 0)) if abs(direction.y) < .95 else Vector((0, 0, 1))
            side = direction.cross(reference).normalized()
            up = direction.cross(side)
            ring = [self.point(p+r*(side*math.cos(a*TAU/n)+up*math.sin(a*TAU/n)), color) for a in range(n)]
            if i:
                self.connect(previous, ring)
            else:
                self.faces.append(ring[::-1])
            previous = ring
        self.faces.append(previous)

    def object(self, name, solid=False, smooth=False):
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata(self.vertices, [], self.faces)
        assert not mesh.validate(), name
        mesh.update()
        attr = mesh.color_attributes.new(name="Pigment", type="FLOAT_COLOR", domain="POINT")
        for i, color in enumerate(self.colors):
            attr.data[i].color = color
        bm = bmesh.new()
        bm.from_mesh(mesh)
        if solid:
            bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
            assert all(e.is_manifold for e in bm.edges) and bm.calc_volume(signed=True) > 0
        bmesh.ops.triangulate(bm, faces=list(bm.faces))
        assert min(f.calc_area() for f in bm.faces) > 1e-10
        bm.to_mesh(mesh)
        bm.free()
        mesh.update()
        for poly in mesh.polygons:
            poly.use_smooth = smooth
        mat = bpy.data.materials.new(name+"Finish")
        if not mat.node_tree:
            mat.use_nodes = True
        mat.use_backface_culling = solid
        tree = mat.node_tree
        pigment = tree.nodes.new("ShaderNodeVertexColor")
        pigment.layer_name = "Pigment"
        bsdf = tree.nodes.get("Principled BSDF")
        tree.links.new(pigment.outputs[0], bsdf.inputs["Base Color"])
        bsdf.inputs["Roughness"].default_value = .39 if solid else .76
        mesh.materials.append(mat)
        ob = bpy.data.objects.new(name, mesh)
        bpy.context.collection.objects.link(ob)
        bpy.context.view_layer.update()
        assert ob.matrix_world.determinant() > 0
        report[name] = {"triangles": len(mesh.polygons), "dimensions_m": list(ob.dimensions)}
        return ob


def race_mark():
    # The contact circle is at z = -0.10. A bead just above it protects
    # the jacket. The grip's two feet intersect the rounded shoulder.
    p = Part()
    profile = [(-.206,.038),(-.200,.086),(-.17,.128),(-.143,.143),(-.115,.150),
               (-.090,.150),(-.084,.146),(-.077,.150),(-.065,.150),(-.059,.146),
               (.109,.144),(.118,.145),(.125,.141),(.142,.132),(.156,.109),
               (.164,.077),(.167,.036)]
    for i, (z, r) in enumerate(profile):
        color = "203644" if i in (0,1,6,7) else "fff5dc" if i in (10,11) else "ff5725"
        ring = [p.point((r*math.cos(TAU*k/32), r*math.sin(TAU*k/32), z), color) for k in range(32)]
        if i:
            p.connect(prev, ring)
        else:
            p.faces.append(ring[::-1])
        prev = ring
    p.faces.append(prev)
    for side in (-1,1):
        x = .052 * side
        p.tube([(x,0,.154),(x,0,.167),(x,0,.172)], [.023,.022,.016], "152737", 12)
    p.tube([(x,0,z) for x,z in [(-.052,.163),(-.052,.185),(-.044,.198),(-.032,.202),
                                  (.032,.202),(.044,.198),(.052,.185),(.052,.163)]],
           [.009,.008,.008,.010,.010,.008,.008,.009], "152737", 10)
    ob = p.object("ClubMark", solid=True, smooth=True)
    assert abs(ob.dimensions.x-.300) < 1e-6
    return ob


def leaf(p, base, angle, reach, height, width, sag, colors):
    # Curled centre fold. Two open sides share normals along the midrib.
    u = Vector((math.cos(angle), math.sin(angle), 0))
    v = Vector((-u.y, u.x, 0))
    z = Vector((0, 0, 1))
    foot = p.point(Vector(base), colors[0])
    for i, t in enumerate([.30,.65]):
        mid = Vector(base) + u*(reach*t) + z*(height*t+sag*4*t*(1-t))
        w = width*(1.0 if not i else .64)
        row = [p.point(mid+v*w*j-z*abs(j)*w*.28, colors[2 if j == 0 else 1]) for j in (-1,0,1)]
        if i:
            p.connect(prev, row, False)
        else:
            p.faces.extend([(foot,row[j],row[j+1]) for j in (0,1)])
        prev = row
    tip = p.point(Vector(base)+reach*u+z*height,colors[2])
    p.faces.extend([(row[j+1],row[j],tip) for j in (0,1)])


def sedge():
    p = Part()
    for k in range(24):
        a = k*2.399
        r = rng.uniform(.015,.11)
        base = Vector((r*math.cos(a),r*math.sin(a),-.047))
        v = Vector((-math.sin(a),math.cos(a),0))
        mid = base + Vector((math.cos(a)*r,math.sin(a)*r,.21-r*.60))
        tip = base + Vector((math.cos(a)*r*2.8,math.sin(a)*r*2.8,.42-r*2.8))
        color = rng.choice(["749844","789539","5f843b","8c9a46","bea554"])
        b = [p.point(base+v*s*.010,"4c4521") for s in (-1,1)]
        m = [p.point(mid+v*s*.009,color) for s in (-1,1)]
        p.connect(b,m,False)
        p.faces.append((m[0],m[1],p.point(tip,"c8bc68" if k%4==0 else "a6bd59")))
    return p.object("Sedge")


def bloom():
    p = Part()
    for k in range(8):
        leaf(p,(0,0,-.06),k*2.399,rng.uniform(.1,.27),rng.uniform(.22,.53),
             .037,.039,("444721","427437","83a94a"))
    p.tube([(0,0,-.07),(.021,0,.37),(.045,0,.56)], [.008,.006,.005], "648738", 5)
    p.tube([(.043,0,.53),(.052,0,.58),(.063,0,.68)], [.012,.024,.004], "7855bf", 7)
    for k in range(17):
        t = k/17
        a = k*2.4
        center = Vector((.044+.016*t,0,.55+.114*t))
        radial = Vector((math.cos(a),math.sin(a),0))
        tangent = Vector((-radial.y,radial.x,0))
        petal = center+radial*(.034-.018*t)
        p.faces.append((p.point(center,"6043a0"),p.point(petal-tangent*.012,"a78aff"),
                        p.point(petal+Vector((0,0,.023)),"dbc4ff"),p.point(petal+tangent*.012,"997aeb")))
    return p.object("Pickerel")


def litter():
    p = Part()
    for x,y,a,l,c in [(-.06,.03,.2,.11,"d6993c"),(.025,.078,1.0,.075,"abbb58"),
                      (.135,-.048,2.8,.108,"cb772d"),(-.185,-.12,4.4,.084,"eac25a")]:
        leaf(p,(x,y,0),a,l,.001,l*.22,.004,("64421f",c,"f2cf79"))
    return p.object("Drift")


def rosette():
    # Nested petals complement the retained five-petal flower at close range.
    p = Part()
    for k in range(13):
        a = k * 2.39996
        inner = k >= 8
        leaf(p, (.004*math.cos(a), .004*math.sin(a), .009), a,
             .023 if inner else .039, .041 if inner else .032,
             .009 if inner else .013, -.004, ("e3a62a", "ffe4cc", "fffcf7"))
    p.tube([(0,0,.011),(0,0,.032),(0,0,.038)], [.007,.015,.010], "ffbb22", 8)
    for k in range(10):
        a = TAU*k/10
        u = Vector((math.cos(a), math.sin(a), 0))
        v = Vector((-u.y, u.x, 0))
        foot = .010*u + Vector((0,0,.031))
        p.faces.append((p.point(foot-.003*v, "b9650c"), p.point(foot+.003*v, "f5b312"),
                        p.point(foot+.005*u+Vector((0,0,.013)), "ffdb35")))
    return p.object("Rosette")


def swimmer():
    # Head points along local X. Striped sides, paired fins and a forked tail.
    p = Part()
    profile = [(-.059,.003,.005),(-.040,.006,.009),(-.010,.013,.017),
               (.025,.015,.018),(.050,.012,.014),(.069,.004,.004)]
    palette = ["8c994e","49593a","35442e","49593a","8c994e","252e24",
               "c4c99f","e9e1bd","c4c99f","252e24"]
    for i,(x,w,h) in enumerate(profile):
        ring = [p.point((x,w*math.cos(j*TAU/10),h*math.sin(j*TAU/10)),palette[j]) for j in range(10)]
        if i:
            p.connect(prev, ring)
        else:
            p.faces.append(ring[::-1])
        prev = ring
    p.faces.append(prev)
    def fin(points):
        indices = [p.point(v,"aa7236" if i else "515835") for i,v in enumerate(points)]
        p.faces.append(indices)
    for side in (-1,1):
        fin([(-.053,0,0),(-.088,0,.019*side),(-.077,0,0)])
        fin([(.035,side*.011,-.004),(.008,side*.021,-.013),(.018,side*.009,-.008)])
        p.tube([(.048,side*.010,.004),(.048,side*.013,.004)], [.004,.003], "141913", 7)
    fin([(-.029,0,.011),(-.019,0,.027),(.009,0,.014)])
    return p.object("Shiner", smooth=True)


def export(name, objects):
    bpy.ops.object.select_all(action="DESELECT")
    for obj in objects:
        obj.select_set(True)
    path = OUT / (name+".glb")
    bpy.ops.export_scene.gltf(filepath=str(path), use_selection=True, export_format="GLB",
                              export_apply=True, export_animations=False, export_yup=True,
                              export_vertex_color="ACTIVE")
    data = path.read_bytes()
    gltf = json.loads(data[20:20+int.from_bytes(data[12:16],"little")])
    assert len(gltf["meshes"]) == len(objects)
    for mesh in gltf["meshes"]:
        primitive, = mesh["primitives"]
        assert "COLOR_0" in primitive["attributes"] and "NORMAL" in primitive["attributes"]


mark = race_mark()
plants = [sedge(), bloom(), litter(), rosette()]
fish = swimmer()
export("club_mark", [mark])
export("bank_flora", plants)
export("shiner", [fish])
for obj, x in zip([mark,*plants,fish], [-.98,-.31,.43,1.02,1.39,1.68], strict=True):
    obj.location.x = x
bpy.ops.object.select_all(action="SELECT")
bpy.ops.wm.save_as_mainfile(filepath=str(OUT/"ClubLake.blend"))
(OUT/"measurements.json").write_text(json.dumps(report, indent=2)+"\n")
print("Lake geometry", report)
