"""Mesh and rig helpers. Input is mm in assembly space, output is metres."""
import json
from math import cos, sin, pi, radians, tau
from pathlib import Path

import bpy
import bmesh
from mathutils import Vector
from mathutils.geometry import tessellate_polygon

SPEC = json.loads(Path(__file__).with_name("dimensions.json").read_text())
D = {k: v["value"] for k, v in SPEC.items() if isinstance(v, dict)}
materials = {}
nodes = {}
groups = {}
origins = {}
skinned = {"Cowl", "Canopy", "Service hatch", "Body film", "Tail film", "Wing film L", "Wing film R",
           "Edge fences L", "Edge fences R"}


def collection(label):
    if label not in groups:
        group = groups[label] = bpy.data.collections.new(label)
        if label in skinned:
            owner = collection("01  •  Covering and fairings")
        elif label in ("Body frame", "Wing frame L", "Wing frame R", "Fin and rudder", "Tailplane"):
            owner = collection("02  •  Timber and composite")
        elif label in ("Motor box", "Motor", "Propeller", "Main gear", "Tail gear"):
            owner = collection("03  •  Propulsion and chassis")
        elif label in ("Servos", "Linkages", "Avionics", "LED rails", "Power"):
            owner = collection("04  •  Systems")
        else:
            owner = bpy.context.scene.collection
        owner.children.link(group)
    return groups[label]


def axes(v):
    """Assembly stations run aft. Blender +Y faces forward, glTF nose is -Z."""
    return Vector((v[0], -v[1], v[2]))


def node(name, pivot=(0, 0, 0), parent="airplane", axis=None):
    ob = bpy.data.objects.new(name, None)
    collection("00  •  Controls").objects.link(ob)
    ob.empty_display_type = 'PLAIN_AXES'
    ob.empty_display_size = .024
    origins[name] = Vector(pivot)
    nodes[name] = ob
    if parent:
        ob.parent = nodes[parent]
        ob.location = axes(origins[name] - origins[parent]) * .001
    if axis is not None:
        ob.lock_rotation = tuple(i != axis for i in range(3))
        ob["axis"] = "XYZ"[axis]
    return ob


def rig():
    _, hinge, _, _, _ = D["wing"]
    _, _, elev, z, rudder = D["tail"]
    node("airplane", parent=None)
    node("motor", (0, 252, 0))
    node("propeller", (0, 45, 0), "motor", 1)
    node("gear")
    node("tail_steer", (0, rudder, -96), "gear", 2)
    node("wheel_tail", (0, 1380, -149), "tail_steer", 0)
    node("hatch", (0, 432, 64))
    node("service_lid", (0, 1100, 41))
    node("cowling", (0, 252, 0))
    for s, tag in ((-1, "L"), (1, "R")):
        node("wheel_" + tag, (218*s, 263, -252), "gear", 0)
        node("wing_" + tag, (82*s, 395, 0))
        node("aileron_" + tag + "_hinge", (s*86, hinge, 0), "wing_" + tag, 0)
    node("elevator_hinge", (0, elev, z), axis=0)
    node("rudder_hinge", (0, rudder, 0), axis=2)


def mesh(name, verts, faces, mat, parent, group, smooth=False, bevel=0):
    me = bpy.data.meshes.new(name)
    pos = [Vector(v) for v in verts]
    origin = sum(pos, Vector()) / len(pos)
    me.from_pydata([axes(v-origin)*.001 for v in pos], [], list(faces))
    me.materials.append(materials[mat] if isinstance(mat, str) else mat)
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    if bm.calc_volume(signed=True) < 0:
        bmesh.ops.reverse_faces(bm, faces=list(bm.faces))
    bm.to_mesh(me)
    bm.free()
    if smooth:
        me.shade_smooth()
        me.set_sharp_from_angle(angle=radians(35))
    obj = bpy.data.objects.new(name, me)
    collection(group).objects.link(obj)
    obj.parent = nodes[parent]
    obj.location = axes(origin-origins[parent])*.001
    if bevel:
        mod = obj.modifiers.new("Edge break", "BEVEL")
        mod.width = bevel*.001
        mod.segments = 3
        mod.harden_normals = True
        mod.limit_method = "ANGLE"
        mod.angle_limit = radians(32)
    return obj


def punch(part, tool):
    """Open a passage through a curved sheet before projecting the film."""
    mod = part.modifiers.new("Service cut", "BOOLEAN")
    mod.operation = 'DIFFERENCE'
    mod.object = tool
    mod.solver = 'EXACT'
    bpy.context.view_layer.update()
    with bpy.context.temp_override(object=part, active_object=part):
        bpy.ops.object.modifier_apply(modifier=mod.name)
    data = tool.data
    bpy.data.objects.remove(tool, do_unlink=True)
    bpy.data.meshes.remove(data)


def loft(name, rings, mat, parent, group, smooth=False, bevel=0, loop=False):
    n = len(rings[0])
    assert all(len(ring) == n for ring in rings)
    faces = []
    for i in range(len(rings) if loop else len(rings)-1):
        a, b = i*n, ((i+1) % len(rings))*n
        for j in range(n):
            k = (j+1) % n
            faces.append((a+j, a+k, b+k, b+j))
    if not loop:
        faces += [tuple(reversed(range(n))), tuple(range((len(rings)-1)*n, len(rings)*n))]
    return mesh(name, [p for ring in rings for p in ring], faces, mat, parent, group, smooth, bevel)


def box(name, center, size, mat, parent, group, bevel=0):
    return beam(name, Vector(center)-Vector((0, 0, size[2]/2)),
                Vector(center)+Vector((0, 0, size[2]/2)), size[0], size[1],
                mat, parent, group, bevel, (0, 1, 0))


def beam(name, a, b, w, h, mat, parent, group, bevel=.18, up=(0, 0, 1)):
    a, b = Vector(a), Vector(b)
    t = (b-a).normalized()
    if abs(t.dot(Vector(up))) > .999:
        up = (0, 1, 0)
    x = Vector(up).cross(t).normalized() * (w*.5)
    y = t.cross(x).normalized() * (h*.5)
    return loft(name, [[p-x-y, p+x-y, p+x+y, p-x+y] for p in (a, b)],
                mat, parent, group, bevel=bevel)


def wire(name, points, radius, mat, parent, group, n=8):
    line = [Vector(p) for p in points]
    u = (line[1]-line[0]).orthogonal().normalized()
    rings = []
    for i, p in enumerate(line):
        t = (line[min(i+1, len(line)-1)] - line[max(i-1, 0)]).normalized()
        v = t.cross(u).normalized()
        u = v.cross(t)
        rings.append([p + radius*(cos(tau*j/n)*u + sin(tau*j/n)*v) for j in range(n)])
    return loft(name, rings, mat, parent, group, True)


def rod(name, a, b, radius, mat, parent, group, n=12):
    return wire(name, (a, b), radius, mat, parent, group, n)


def sleeve(name, a, b, inner, outer, mat, parent, group, n=32):
    """A bored tube with annular end faces, including the two cut edges."""
    a, b = Vector(a), Vector(b)
    axis = (b-a).normalized()
    u = axis.orthogonal().normalized()
    v = axis.cross(u)
    return loft(name, [[p+r*(u*cos(tau*j/n)+v*sin(tau*j/n)) for j in range(n)]
                       for p, r in ((a, inner), (a, outer), (b, outer), (b, inner))],
                mat, parent, group, True, loop=True)


def ellipse(x, y, a, b, n=24):
    return [(x+a*cos(tau*i/n), y+b*sin(tau*i/n)) for i in range(n)]


def rounded(x, y, w, h, r, n=4):
    return [(x+sx*(w/2-r)+r*cos(t), y+sy*(h/2-r)+r*sin(t))
            for j, (sx, sy) in enumerate(((1, 1), (-1, 1), (-1, -1), (1, -1)))
            for i in range(n+1) for t in [(j+i/n)*pi/2]]


def plate(name, outline, cuts, mapping, thickness, mat, parent, group, bevel=.18, ridge=None):
    """Cut a profiled sheet in 2D, then map its two faces into the airframe."""
    rings = [outline, *cuts]
    loops = [[Vector((x, y, 0)) for x, y in ring] for ring in rings]
    cap = tessellate_polygon(loops)
    n = sum(map(len, loops))
    verts = [mapping(x, y, t) for t in (-thickness/2, thickness/2)
             for ring in rings for x, y in ring]
    faces = [tuple(i+off for i in tri) for off in (0, n) for tri in cap]
    start = 0
    for ring in rings:
        for i in range(len(ring)):
            a, b = start+i, start+(i+1) % len(ring)
            if ridge and a == 0:
                # Replace the first square edge with a full-span V nose.
                p = len(verts)
                verts.extend(mapping(x, y, 0) for x, y in ridge)
                faces.extend([(a, b, p+1, p), (p, p+1, b+n, a+n),
                              (a, p, a+n), (b, b+n, p+1)])
            else:
                faces.append((a, b, b+n, a+n))
        start += len(ring)
    return mesh(name, verts, faces, mat, parent, group, bevel=bevel)


def film(ob, project, reverse=None):
    """Project one continuous print onto independent hinged surfaces."""
    me = ob.data
    coords = [axes(v.co + ob.location)*1000 + origins[ob.parent.name] for v in me.vertices]
    uv = me.uv_layers.new(name="Print")
    if reverse:
        me.materials.append(materials[reverse])
    for face in me.polygons:
        side = face.normal.z < -.001
        if reverse and side:
            face.material_index = 1
        for i in face.loop_indices:
            uv.data[i].uv = project(*coords[me.loops[i].vertex_index])
    return ob
