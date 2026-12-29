"""Small Blender construction kit. Draw in mm, station increasing aft."""
import json
import math
from math import pi, sin, cos, tau
from pathlib import Path

import bmesh
import bpy
from mathutils import Matrix, Vector

DESIGN = json.loads(Path(__file__).with_name('design.json').read_text())
MATS = {}
ORIGINS = {}
BUNDLES_PER_METRE = 795
ROOT = None
COL = None


def paint(key, hexstr, metal=0, rough=.32, coat=.25):
    mat = bpy.data.materials.new(key)
    h = hexstr.lstrip('#')
    def linear(channel):
        c = int(channel, 16)/255
        return c/12.92 if c < .04045 else ((c+.055)/1.055)**2.4
    color = tuple(linear(h[i:i+2]) for i in (0, 2, 4)) + (1,)
    mat.diffuse_color = color
    mat.use_backface_culling = True
    p = mat.node_tree.nodes.get("Principled BSDF")
    for name, value in [('Base Color', color), ('Metallic', metal), ('Roughness', rough),
                        ('Coat Weight', coat), ('Coat Roughness', .16)]:
        p.inputs[name].default_value = value
    MATS[key] = mat
    return mat


def palette():
    paint('white','f6f6ef',.13,.255,.52)
    paint('red','d20c2d',.24,.235,.64)
    paint('vermillion','ff4223',.22,.226,.58)
    paint('ruby','880629',.26,.255,.6)
    paint('navy','101e39',.38,.25,.5)
    paint('gold','edb960',.76,.28,.4)
    paint('burnished gold','a36b1c',.47,.34,.23)
    paint('black','151821',.1,.45,.12)
    paint('ink','090e19',0,.55,.04)
    paint('rubber','1c1e24',0,.6,.02)
    paint('alloy','c4c9ce',.86,.25)
    paint('steel','717d90',.9,.29)
    paint('graphite','303542',.51,.32)
    paint('cream','e5c189',0,.475,.06)
    paint('foam','b88148',.07,.57,.05)
    paint('smoke','194366',.68,.157,.85)
    paint('cerulean','25527a',.66,.18,.69)
    paint('copper','ba5937',.79,.27)
    # A quiet resin finish for cut plates and narrow carbon parts.
    paint('carbon','222633',.21,.32,.34)
    cloth = paint('Bias weave','252b34',.22,.32,.36)
    MATS['cloth'] = cloth
    nt = cloth.node_tree
    bs = nt.nodes.get('Principled BSDF')
    def node(kind,x,y):
        n = nt.nodes.new('ShaderNode'+kind)
        n.location = (x,y)
        return n
    # Orthogonal bundles cross in relief. A smooth crossover keeps the
    # highlights continuous across the resin instead of cutting square ridges.
    uv = node('TexCoord',-1410,170)
    axes = node('SeparateXYZ',-1200,170)
    nt.links.new(uv.outputs['UV'],axes.inputs[0])
    cross = node('Math',-605,170)
    cross.operation = 'MULTIPLY'
    for i in (0,1):
        phase = node('Math',-1000,220-230*i)
        phase.operation = 'MULTIPLY'
        phase.inputs[1].default_value = pi*BUNDLES_PER_METRE
        nt.links.new(axes.outputs[i],phase.inputs[0])
        wave = node('Math',-800,220-230*i)
        wave.operation = 'SINE'
        nt.links.new(phase.outputs[0],wave.inputs[0])
        nt.links.new(wave.outputs[0],cross.inputs[i])
    profile = node('Math',-410,170)
    profile.operation = 'MULTIPLY_ADD'
    profile.inputs[1].default_value = .5
    profile.inputs[2].default_value = .5
    nt.links.new(cross.outputs[0],profile.inputs[0])
    sheen = node('ValToRGB',-210,310)
    sheen.color_ramp.elements[0].color = (.012,.017,.024,1)
    sheen.color_ramp.elements[1].color = (.026,.033,.043,1)
    nt.links.new(profile.outputs[0],sheen.inputs[0])
    nt.links.new(sheen.outputs[0],bs.inputs['Base Color'])
    bump = node('Bump',-200,-50)
    bump.inputs['Strength'].default_value = .21
    bump.inputs['Distance'].default_value = .000055
    nt.links.new(profile.outputs[0],bump.inputs['Height'])
    nt.links.new(bump.outputs[0],bs.inputs['Normal'])
    bs.location = (150,290)
    nt.nodes.get('Material Output').location = (490,290)


def group(name):
    global COL
    COL = bpy.data.collections.get(name)
    if COL is None:
        COL = bpy.data.collections.new(name)
        bpy.context.scene.collection.children.link(COL)


def xyz(pt):
    return Vector((pt[0]*.001, -pt[1]*.001, pt[2]*.001))


def attach(name, data, center, parent):
    obj = bpy.data.objects.new(name, data)
    COL.objects.link(obj)
    obj.parent = parent or ROOT
    ORIGINS[obj] = xyz(center)
    obj.location = ORIGINS[obj] - ORIGINS.get(obj.parent, Vector())
    return obj


def pivot(name, center, parent=None):
    obj = attach(name, None, center, parent)
    obj.empty_display_type = 'PLAIN_AXES'
    obj.empty_display_size = .016
    return obj


def init():
    global ROOT
    bpy.ops.wm.read_factory_settings(use_empty=True)
    palette()
    group("00  ·  ARIA  /  27")
    ROOT = pivot("airplane",(0,0,0))
    ROOT['designation'] = 'ARIA / 27     •     F3A     /     10S     /     COAXIAL'
    scene = bpy.context.scene
    scene.unit_settings.system = 'METRIC'
    scene.unit_settings.length_unit = 'MILLIMETERS'


def mesh(name, verts, faces, mat, parent=None, smooth=True, bevel=0):
    data = bpy.data.meshes.new(name)
    # Local vertex positions keep remote hardware editable at its own centre.
    center = tuple((min(v)+max(v))*.5 for v in zip(*verts))
    origin = xyz(center)
    data.from_pydata([xyz(v)-origin for v in verts], [], faces)
    if isinstance(mat, str):
        data.materials.append(MATS[mat])
    else:
        assert len(faces)==len(mat), name
        slots = dict.fromkeys(mat)
        for i,k in enumerate(slots):
            slots[k] = i
            data.materials.append(MATS[k])
        data.polygons.foreach_set('material_index', [slots[k] for k in mat])
    bm = bmesh.new()
    bm.from_mesh(data)
    bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
    bm.to_mesh(data)
    bm.free()
    if smooth:
        data.shade_smooth()
        data.set_sharp_from_angle(angle=math.radians(38))
    else:
        data.shade_flat()
    obj = attach(name, data, center, parent)
    if bevel:
        mod = obj.modifiers.new('Edge radius', 'BEVEL')
        mod.width = bevel*.001
        mod.segments = 3
        mod.limit_method = 'ANGLE'
        mod.angle_limit = math.radians(35)
        mod.harden_normals = True
    return obj


def strips(n, rows, cyclic=True, loop=False):
    return [(i*n+j, i*n+(j+1)%n, ((i+1)%rows)*n+(j+1)%n, ((i+1)%rows)*n+j)
            for i in range(rows if loop else rows-1)
            for j in range(n if cyclic else n-1)]


def loft(name, rows, mat, parent=None, smooth=True, bevel=0, loop=False, paired=False, section_end=None):
    n = len(rows[0])
    faces = strips(n, len(rows), loop=loop)
    if section_end:
        assert n%2 == 1 and not loop
        # Spread each end across the section with a single triangle at the nose.
        for start in (0,n*(len(rows)-1)):
            k = start+(n-1 if section_end=='aft' else 0)
            faces.append((k,start+(k-start+1)%n,start+(k-start-1)%n))
            for i in range(1,n//2):
                faces.append(tuple(start+(k-start+j)%n for j in (i,i+1,-i-1,-i)))
        if not isinstance(mat,str):
            mat = mat[:-2]+[m for m in mat[-2:] for _ in range(n//2)]
    elif paired:
        # Close both ends of a thin folded strip with quads. Tessellating a
        # single long cap can produce zero area triangles at collinear points.
        assert not loop and n % 2 == 0
        for start in (0,n*(len(rows)-1)):
            faces.extend((start+j,start+j+1,start+n-2-j,start+n-1-j) for j in range(n//2-1))
        if not isinstance(mat, str):
            mat = mat[:-2]+[m for m in mat[-2:] for _ in range(n//2-1)]
    elif not loop:
        faces += [tuple(range(n)), tuple(range(n*(len(rows)-1),n*len(rows)))]
    return mesh(name,[p for row in rows for p in row],faces,mat,parent,smooth,bevel)


def box(name,center,size,mat,bevel=0,parent=None):
    x,y,z = center
    a,b,c = [d/2 for d in size]
    return loft(name,[[(x-a,y-b,h),(x+a,y-b,h),(x+a,y+b,h),(x-a,y+b,h)]
                      for h in (z-c,z+c)],mat,parent,False,bevel)


def frame(axis):
    w = Vector(axis).normalized()
    u = w.orthogonal().normalized()
    return u, w.cross(u)


def circle(center, axis, r, n):
    u,v = frame(axis)
    return [Vector(center)+r*(u*cos(tau*j/n)+v*sin(tau*j/n)) for j in range(n)]


def _bias_wrap(data,n,sections):
    """Map each (axial distance, radius) ring in mm, including planar ends."""
    uv = data.uv_layers.new(name='Wrap')
    bias = .001/math.sqrt(2)
    for face in data.polygons:
        ids = face.vertices
        flat = len({sections[k//n][0] for k in ids}) == 1
        seam = not flat and any(k%n==n-1 for k in ids)
        for loop in face.loop_indices:
            row,j = divmod(data.loops[loop].vertex_index,n)
            u,r = sections[row]
            if flat:
                u,v = r*cos(tau*j/n),r*sin(tau*j/n)
            else:
                # Round the circumference to whole weave repeats so both
                # diagonals meet at the back of each cylindrical surface.
                periods = round(tau*r*bias*BUNDLES_PER_METRE/2)
                v = 2*periods*(n if seam and j==0 else j)/(n*bias*BUNDLES_PER_METRE)
            uv.data[loop].uv = ((u-v)*bias,(u+v)*bias)


def tube(name,a,b,r,mat,n=24,bevel=0,parent=None):
    axis = Vector(b)-Vector(a)
    woven = mat=='carbon' and r>=2.5
    part = loft(name,[circle(q,axis,r,n) for q in (a,b)],'cloth' if woven else mat,parent,n>8,bevel)
    if woven:
        _bias_wrap(part.data,n,[(0,r),(axis.length,r)])
    return part


def ring(name,center,axis,major,minor,mat,parent=None):
    c = Vector(center)
    u,v = frame(axis)
    w = Vector(axis).normalized()
    rows = []
    for i in range(36):
        d = u*cos(tau*i/36)+v*sin(tau*i/36)
        rows.append([c+d*(major+minor*cos(tau*j/10))+w*minor*sin(tau*j/10) for j in range(10)])
    return loft(name,rows,mat,parent,loop=True)


def ball(name,center,radii,mat,parent=None):
    a,b,c = radii if hasattr(radii,'__iter__') else (radii,)*3
    x,y,z = center
    rows = []
    for i in range(13):
        t = (i/12-.5)*(pi-.05)
        rows.append([(x+a*cos(t)*cos(tau*j/20),y+b*cos(t)*sin(tau*j/20),z+c*sin(t)) for j in range(20)])
    return loft(name,rows,mat,parent)


def cable(name,points,r,mat,parent=None):
    # Parallel transport avoids kinks when the curve crosses a coordinate plane.
    ps = [Vector(p) for p in points]
    u,v = frame(ps[1]-ps[0])
    rows = []
    for i,p in enumerate(ps):
        tangent = (ps[min(i+1,len(ps)-1)]-ps[max(i-1,0)]).normalized()
        v = tangent.cross(u).normalized()
        u = v.cross(tangent)
        rows.append([p+r*(u*cos(tau*j/10)+v*sin(tau*j/10)) for j in range(10)])
    return loft(name,rows,mat,parent)


def label(name,text,center,right,up,height,mat,parent=None):
    data = bpy.data.curves.new(name,'FONT')
    data.body = text
    data.align_x = 'CENTER'
    data.align_y = 'CENTER'
    data.size = height*.00135
    data.extrude = .00004
    data.resolution_u = 5
    data.materials.append(MATS[mat])
    obj = attach(name,data,center,parent)
    a,b = xyz(right).normalized(),xyz(up).normalized()
    obj.rotation_euler = Matrix((a,b,a.cross(b))).transposed().to_euler()
    return obj


# Bake apertures into the master so every view layer sees the same cut faces.
_CUTS = {}


def cut(part, tool):
    _CUTS.setdefault(part, []).append(tool)
    mod = part.modifiers.new('Service clearance','BOOLEAN')
    mod.operation = 'DIFFERENCE'
    mod.solver = 'MANIFOLD'
    mod.object = tool


def bore(name,x0,x1,s,z,inner,outer,mat='carbon',n=40):
    sections = [(x0,inner),(x0,outer),(x1,outer),(x1,inner)]
    woven = mat=='carbon'
    part = loft(name,[[(x,s+r*cos(tau*i/n),z+r*sin(tau*i/n)) for i in range(n)]
                      for x,r in sections],'cloth' if woven else mat,loop=True)
    if woven:
        _bias_wrap(part.data,n,sections)
    return part


def finish_cuts():
    bpy.context.view_layer.update()
    dg = bpy.context.evaluated_depsgraph_get()
    baked = {obj:bpy.data.meshes.new_from_object(obj.evaluated_get(dg),depsgraph=dg)
             for obj in _CUTS}
    for obj, data in baked.items():
        assert len(data.polygons), obj.name
        old = obj.data
        obj.modifiers.clear()
        obj.data = data
        bpy.data.meshes.remove(old)
        data.name = obj.name
        data.set_sharp_from_angle(angle=math.radians(38))
    for tool in set(t for tools in _CUTS.values() for t in tools):
        data = tool.data
        bpy.data.objects.remove(tool, do_unlink=True)
        bpy.data.meshes.remove(data)
    _CUTS.clear()


def follow(output, control, axis, ratio):
    # A simple Euler channel driver works with auto-execution disabled.
    driver = output.driver_add('rotation_euler',axis).driver
    var = driver.variables.new()
    var.name = 'angle'
    var.type = 'SINGLE_PROP'
    var.targets[0].id = control
    var.targets[0].data_path = 'rotation_euler[%d]'%axis
    driver.expression = 'angle * %.9f'%ratio


def reach(rod, target, length):
    track = rod.constraints.new('STRETCH_TO')
    track.target = target
    track.rest_length = length*.001
    track.volume = 'NO_VOLUME'
    track.keep_axis = 'SWING_Y'
