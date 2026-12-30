"""Export and re-import two closed Aria previews beside the loaded master.

blender -b --factory-startup --disable-autoexec Aria-27.blend --python-exit-code 1 -P preview.py

Each pivot carries one neutral-pose batch. There are no animation tracks,
constraints or service views in these derivatives. The original scene is
read once, then all processing takes place in disposable empty scenes.
"""
from collections import defaultdict
from hashlib import sha256
import json
from pathlib import Path
import struct

import bpy
import numpy as np


# Exterior includes some structure to make the inspection rig operable.
# Pick up only the parts that contribute to a closed presentation.
EXTERIOR = {
    '01': (), '03': (), '04': (), '10': (), '11': (), '12': (), '13': (),
    '16': (), '17': (), '30': (), '31': (), '50': (), '52': (),
    '02': ('Petrol blue canopy', 'Canopy reveal', 'Hatch end return', 'Hatch return', 'Latch washer', 'Flush socket'),
    '09': ('Fixed post closeout', 'Hinge spool', 'Rudder hinge', 'Rudder horn',
           'Clevis pivot', 'Swage collar', 'Ball eye'),
    '18': ('Swept interplane', 'Strut gasket', 'Strut bezel', 'Strut cap', 'Strut hex'),
    '19': ('Hatch screw', 'Hatch slot', 'Servo access', 'Inspection seal', 'Flexible boot',
           'Servo arm', 'Control horn', 'Pushrod', 'M2 threaded end', 'Locknut', 'Ball link', 'Pivot pin'),
    '45': ('Braided rudder aft', 'Rudder cable exit fairing', 'Fairlead liner')
}
MOBILE_OMIT = (
    'Hinge ', 'Rudder hinge', 'Alignment mark', 'Hatch screw', 'Hatch slot',
    'Strut hex', 'Locknut', 'M2 threaded end', 'Pivot pin',
    'Clevis pivot', 'Ball eye', 'Intake vane',
    'Flush socket', 'Cowl lock'
)
# Metallic and roughness estimates for opaque core glTF PBR. Pigment stays
# independent on each face corner so two paints can share a primitive.
FINISH = {
    'Lacquer': (.18, .26), 'Smoked canopy': (.52, .18), 'Hardware': (.81, .29),
    'Laminate': (.19, .34), 'Rubber': (.02, .61),
}


def finish(name, mobile):
    if name in ('smoke', 'cerulean'):
        return 'Lacquer' if mobile else 'Smoked canopy'
    if name in ('gold', 'burnished gold', 'alloy', 'steel'):
        return 'Hardware'
    if name == 'rubber':
        return 'Laminate' if mobile else 'Rubber'
    if name in ('Bias weave', 'carbon', 'graphite', 'ink', 'black'):
        return 'Laminate'
    return 'Lacquer'


def array(items, attr, width, dtype=np.float32):
    a = np.empty((len(items), width), dtype)
    items.foreach_get(attr, a.reshape(-1))
    return a


def geometry(mesh):
    p = array(mesh.vertices, 'co', 3)
    t = array(mesh.loop_triangles, 'vertices', 3, np.int32)
    k = array(mesh.loop_triangles, 'material_index', 1, np.int32).ravel()
    return p, t, k


def mobile_skip(name, group):
    if name.startswith(MOBILE_OMIT):
        return True
    return group in ('50', '52') and any(part in name for part in (
        ' washer', ' socket', ' rim bolt', ' axle spacer', ' thrust seal', ' shank'))


def snapshot():
    scene = bpy.context.scene
    exterior = next(v for v in scene.view_layers if v.name.endswith('Exterior'))
    dg = bpy.context.evaluated_depsgraph_get()
    pivots = {o.name: o.evaluated_get(dg).matrix_world.copy() for o in scene.objects
              if o.name in ('airplane', 'propeller', 'propeller_rear') or o.name.endswith('_hinge')}
    assert len(pivots) == 10
    palette = {m.name: tuple(m.diffuse_color) for m in bpy.data.materials}
    indices = {name: i for i, name in enumerate(palette)}
    parts = defaultdict(list)
    for ob in exterior.objects:
        group = ob.users_collection[0].name[:2]
        if ob.type != 'MESH' or group not in EXTERIOR:
            continue
        name = ob.name
        if EXTERIOR[group] and not name.startswith(EXTERIOR[group]):
            continue
        if name.startswith(('Cowl stud', 'Cowl anchor', 'Latch plunger')) or name.endswith(
                ('retaining nut', 'prop washer', 'spinner stud', 'knurled collar')):
            continue
        parent = ob.parent
        while parent.name not in pivots:
            parent = parent.parent
        owner = parent.name
        obj = ob.evaluated_get(dg)
        mesh = obj.data
        p, t, k = geometry(mesh)
        # Work in pivot space. The sweep of each hinge remains in the node
        # basis, including the inverse rest transform on the source panels.
        mat = np.array(pivots[owner].inverted() @ obj.matrix_world)
        p = p @ mat[:3, :3].T + mat[:3, 3]
        normals = array(mesh.corner_normals, 'vector', 3) @ np.linalg.inv(mat[:3, :3])
        loop = array(mesh.loop_triangles, 'loops', 3, np.int32)
        pigments = [slot.name for slot in mesh.materials]
        keep = np.ones(len(t), dtype=bool)
        # Keep moulded lips, visible seams, hinge bevels and coloured caps.
        # The cream sandwich lining is occluded with the access bays shut.
        if group in ('01', '03', '10', '11', '12', '13') and 'cream' in pigments:
            keep &= k != pigments.index('cream')
        if (name.startswith('Petrol blue canopy') or name.endswith('wheel pant')) and 'carbon' in pigments:
            keep &= k != pigments.index('carbon')
        if group == '04':
            # Exterior enamel only. The reverse and the edges are embedded
            # in the shell. First six vertices per ribbon row face outwards.
            keep &= np.all(t % 12 < 6, axis=1)
            assert keep.any(), name
        if not keep.any():
            continue
        used, index = np.unique(t[keep].ravel(), return_inverse=True)
        paint = np.array([indices[s] for s in pigments], np.int32)
        # The last 56 mm of the panel is a compound radius. A free edge
        # collapse here can move well beyond the swept leading edge while
        # still passing a whole-aircraft bounding-box test.
        protect = np.zeros(len(used), dtype=bool)
        if '• D-box' in name or '• moving foil' in name:
            x = abs(world(p[used], pivots[owner])[:, 0])
            protect = x >= x.max() - .05601
        if len(used) <= 72 or name.startswith(('Petrol blue canopy', 'Rudder horn',
                'Braided rudder aft', 'Swage collar', 'Fairlead liner', 'Control horn', 'Pushrod')):
            protect[:] = True
        # Tiny disconnected fittings must not vanish when the rest of
        # their motion batch has reached its protected minimum.
        protect[p[used].argmin(axis=0)] = True
        protect[p[used].argmax(axis=0)] = True
        parts[owner].append((mobile_skip(name, group), p[used], index.reshape(-1, 3),
                             paint[k[keep]], normals[loop[keep]], protect))
    assert parts.keys() == pivots.keys()
    return pivots, palette, parts


def combine(parts, mobile):
    points, faces, colours, normals, protected, bounds = [], [], [], [], [], []
    offset = 0
    for fine, p, t, pigment, normal, mask in parts:
        if fine and mobile:
            continue
        points.append(p)
        faces.append(t+offset)
        colours.append(pigment)
        normals.append(normal)
        protected.append(mask)
        bounds.append((len(p), p.min(axis=0), p.max(axis=0)))
        offset += len(p)
    return (*[np.concatenate(v) for v in (points, faces, colours, normals, protected)], bounds)


def anchors(p, t, pigments):
    """Prevent collapse across paint lines, open boundaries and extrema."""
    lo = np.full(len(p), np.iinfo(np.int32).max, np.int32)
    hi = np.full(len(p), -1, np.int32)
    np.minimum.at(lo, t, pigments[:, None])
    np.maximum.at(hi, t, pigments[:, None])
    lock = lo != hi
    edges = np.concatenate([t[:, [0, 1]], t[:, [1, 2]], t[:, [2, 0]]])
    edges.sort(axis=1)
    _, first, counts = np.unique(edges[:, 0]*np.int64(len(p))+edges[:, 1],
                                 return_index=True, return_counts=True)
    lock[edges[first[counts != 2]]] = True
    lock |= np.any((p == p.min(axis=0)) | (p == p.max(axis=0)), axis=1)
    # The split fuselage and canopy meet on the centre plane.
    lock |= abs(p[:, 0]) < 1e-7
    return lock


def reduce_batch(name, parts, materials, mobile):
    p, t, pigment, normal, protected, bounds = combine(parts, mobile)
    mesh = bpy.data.meshes.new('Working surface')
    mesh.from_pydata(p.tolist(), [], t.tolist())
    for m in materials:
        mesh.materials.append(m)
    mesh.polygons.foreach_set('material_index', pigment.astype(np.int32))
    # Carry the master's corner normals through each collapse. Recomputing
    # them on the coarse long triangles makes the specular bands ripple.
    attr = mesh.attributes.new('Surface normal', 'FLOAT_VECTOR', 'CORNER')
    attr.data.foreach_set('vector', normal.astype(np.float32).ravel())
    # Each source object is a separate island in this batch. Preserve
    # its identity through simplification to bound each fitting separately.
    island = mesh.attributes.new('Source island', 'INT', 'POINT')
    sizes = [size for size, _, _ in bounds]
    island.data.foreach_set('value', np.repeat(np.arange(len(sizes), dtype=np.int32), sizes))
    tmp = bpy.data.objects.new('Reduce '+name, mesh)
    bpy.context.scene.collection.objects.link(tmp)
    free = tmp.vertex_groups.new(name='Inside paint fields')
    lock = anchors(p, t, pigment) | protected
    # Protect whole treads. An unconstrained neighbouring collapse can
    # overshoot the floor even when the bottom contact vertex is pinned.
    rubber = next(i for i, tag in enumerate(materials) if tag.name == 'Source rubber')
    lock[t[pigment == rubber]] = True
    free.add(np.flatnonzero(~lock).tolist(), 1., 'REPLACE')
    mod = tmp.modifiers.new('Paint-preserving collapse', 'DECIMATE')
    mod.decimate_type = 'COLLAPSE'
    mod.vertex_group = free.name
    # Budget only the free vertices. Counting protected paint lines
    # against the target can exhaust the entire curved field between them.
    ratio = .105 if mobile else .365
    mod.ratio = ratio + (1-ratio)*float(lock.mean())
    mod.use_collapse_triangulate = True
    mesh.update()
    dg = bpy.context.evaluated_depsgraph_get()
    out = tmp.evaluated_get(dg).data
    pts, tri, colour = geometry(out)
    ids = array(out.attributes['Source island'].data, 'value', 1, np.int32).ravel()
    assert np.all(ids[tri] == ids[tri[:, :1]])
    lo = np.array([lower for _, lower, _ in bounds])
    hi = np.array([upper for _, _, upper in bounds])
    pts = np.clip(pts, lo[ids], hi[ids]).astype(np.float32)
    corners = array(out.loop_triangles, 'loops', 3, np.int32)
    n = array(out.attributes['Surface normal'].data, 'vector', 3)[corners]
    bpy.data.objects.remove(tmp, do_unlink=True)
    bpy.data.meshes.remove(mesh)
    a, b, c = pts[tri].transpose(1, 0, 2)
    cross = np.cross(b-a, c-a)
    length = np.linalg.norm(cross, axis=1)
    # A closed component reduced to a flat remnant can leave opposed
    # triangles using the same vertices. Discard both before building loops.
    _, inverse, counts = np.unique(np.sort(tri, axis=1), axis=0,
                                   return_inverse=True, return_counts=True)
    valid = (length > 1.e-15) & (counts[inverse.ravel()] == 1)
    face_n = cross / np.maximum(length[:, None], 1.e-15)
    n /= np.maximum(np.linalg.norm(n, axis=2, keepdims=True), 1.e-10)
    n = np.where((n*face_n[:, None]).sum(axis=2, keepdims=True) > .35, n, face_n[:, None])
    assert valid.any() and np.isfinite(n).all()
    assert len(np.unique(ids[tri[valid, 0]])) == len(sizes), ('Missing island', name)
    used, index = np.unique(tri[valid].ravel(), return_inverse=True)
    return pts[used], index.reshape(-1, 3), colour[valid], n[valid]


def material(name):
    m = bpy.data.materials.new(name)
    m.use_backface_culling = True
    p = m.node_tree.nodes.get('Principled BSDF')
    p.inputs['Base Color'].default_value = (1, 1, 1, 1)
    p.inputs['Metallic'].default_value, p.inputs['Roughness'].default_value = FINISH[name]
    colour = m.node_tree.nodes.new('ShaderNodeVertexColor')
    colour.layer_name = 'Livery'
    m.node_tree.links.new(colour.outputs['Color'], p.inputs['Base Color'])
    return m


def create_mesh(name, reduced, palette, finishes, mobile):
    p, t, k, n = reduced
    mesh = bpy.data.meshes.new(name+' exterior')
    mesh.from_pydata(p.tolist(), [], t.tolist())
    mesh.shade_smooth()
    # One material slot per used finish, with pigment changes at corners.
    roles = [finish(key, mobile) for key in palette]
    used = sorted({roles[i] for i in np.unique(k)})
    for role in used:
        mesh.materials.append(finishes[role])
    lut = np.array([used.index(s) if s in used else -1 for s in roles], np.int32)
    mesh.polygons.foreach_set('material_index', lut[k])
    attr = mesh.color_attributes.new(name='Livery', type='BYTE_COLOR', domain='CORNER')
    pigment = np.array(list(palette.values()), np.float32)[k]
    attr.data.foreach_set('color', np.repeat(pigment, 3, axis=0).ravel())
    mesh.color_attributes.render_color_index = 0
    mesh.update()
    mesh.normals_split_custom_set(n.reshape(-1, 3).tolist())
    assert not mesh.validate(verbose=True, clean_customdata=False), name
    return mesh


def export(path, pivots, palette, parts, mobile):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.unit_settings.system = 'METRIC'
    finishes = {role: material(role) for role in FINISH}
    tags = [bpy.data.materials.new('Source '+key) for key in palette]
    root = bpy.data.objects.new('airplane', None)
    scene.collection.objects.link(root)
    root.matrix_world = pivots['airplane']
    root['preview'] = 'mobile' if mobile else 'desktop'
    root['pose'] = 'Closed, neutral. No animation tracks.'
    for name, transform in pivots.items():
        pivot = root
        if name != 'airplane':
            pivot = bpy.data.objects.new(name, None)
            scene.collection.objects.link(pivot)
            pivot.parent = root
            pivot.matrix_basis = pivots['airplane'].inverted() @ transform
        reduced = reduce_batch(name, parts[name], tags, mobile)
        mesh = create_mesh(name, reduced, palette, finishes, mobile)
        batch = bpy.data.objects.new(mesh.name, mesh)
        scene.collection.objects.link(batch)
        batch.parent = pivot
        print(path.name, name, len(mesh.polygons), 'triangles', flush=True)
    bpy.context.view_layer.update()
    result = bpy.ops.export_scene.gltf(
        filepath=str(path), export_format='GLB', export_yup=True, export_apply=True,
        export_extras=True, export_animations=False, export_cameras=False, export_lights=False,
        export_texcoords=False, export_normals=True, export_vertex_color='ACTIVE',
        export_all_vertex_colors=False)
    assert result == {'FINISHED'}


def world(points, basis):
    a = np.array(basis)
    return points @ a[:3, :3].T + a[:3, 3]


def verify(path, pivots, original):
    data = path.read_bytes()
    assert data[:4] == b'glTF'
    size = struct.unpack_from('<I', data, 12)[0]
    doc = json.loads(data[20:20+size])
    assert not any(doc.get(k) for k in ('images', 'animations', 'cameras', 'skins'))
    assert not any(m.get('doubleSided') for m in doc['materials'])
    prims = [p for m in doc['meshes'] for p in m['primitives']]
    assert all({'POSITION', 'NORMAL', 'COLOR_0'} <= p['attributes'].keys() for p in prims)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    assert bpy.ops.import_scene.gltf(filepath=str(path)) == {'FINISHED'}
    bpy.context.view_layer.update()
    objs = bpy.context.scene.objects
    for name, mat in pivots.items():
        pivot = objs[name]
        assert np.max(abs(np.array(pivot.matrix_world)-np.array(mat))) < .00001, name
        assert any(o.type == 'MESH' for o in pivot.children), name
    meshes = [o for o in objs if o.type == 'MESH']
    assert len(meshes) == len(pivots)
    points, triangles, vertices = [], 0, 0
    for ob in meshes:
        assert ob.parent.name in pivots and ob.data.color_attributes
        p, t, _ = geometry(ob.data)
        points.append(world(p, ob.matrix_world))
        triangles += len(t)
        vertices += len(p)
    assert triangles == sum(doc['accessors'][p['indices']]['count']//3 for p in prims)
    p = np.concatenate(points)
    bounds = np.array([p.min(axis=0), p.max(axis=0)])
    reference = np.array([original.min(axis=0), original.max(axis=0)])
    error = 1000*np.max(abs(bounds-reference))
    assert error < 1., (path, bounds, reference)
    return {
        'file': path.name, 'sha256': sha256(data).hexdigest(), 'bytes': len(data),
        'nodes': len(objs), 'meshes': len(meshes), 'primitives': len(prims),
        'materials': len(doc['materials']), 'vertices': vertices, 'triangles': triangles,
        'size_mm': [round(float(mm), 4) for mm in (bounds[1]-bounds[0])*1000],
        'max_bound_error_mm': round(float(error), 6),
    }


def main():
    assert bpy.app.background and bpy.data.filepath
    source = Path(bpy.data.filepath).resolve()
    digest = sha256(source.read_bytes()).hexdigest()
    pivots, palette, parts = snapshot()
    original = np.concatenate([world(p, pivots[key]) for key in parts for _, p, *_ in parts[key]])
    report = {'source_sha256': digest, 'blender': bpy.app.version_string, 'pivots': sorted(pivots)}
    for tier in ('desktop', 'mobile'):
        path = source.with_name(source.stem+'-'+tier+'.glb')
        export(path, pivots, palette, parts, tier == 'mobile')
        report[tier] = verify(path, pivots, original)
    assert report['mobile']['triangles'] < report['desktop']['triangles']
    assert sha256(source.read_bytes()).hexdigest() == digest
    payload = json.dumps(report, indent=2)
    source.with_name('preview.json').write_text(payload+'\n', encoding='utf8')
    print(payload, flush=True)


if __name__ == '__main__':
    main()
