"""SC-HUM-14 stage 3: bake one shaped person to a single atlas and export the meshes of each quality tier.

    blender --background --factory-startup --python bake_people.py -- shaped.blend OUT_DIR <id>

Pilots (they hold the transmitter) get <id>_high.gltf and <id>_medium.gltf, everyone else <id>_medium.gltf: one mesh,
one Human.atlas material, second UV set = shading class and roughness (population_person.gdshader). <id>_low.json is a
small vertex-coloured mesh for the static scenery cells. A pilot's two textured tiers share one UV layout, so Medium
only uses smaller maps and fewer triangles.
"""
import json
import math
import sys
import time
from pathlib import Path

import bmesh
import bpy
import numpy
from mathutils import Vector
from mathutils.bvhtree import BVHTree

SOURCE, OUT, NAME = Path(sys.argv[-3]).resolve(), Path(sys.argv[-2]).resolve(), sys.argv[-1]
OUT.mkdir(parents=True, exist_ok=True)
bpy.ops.wm.open_mainfile(filepath=str(SOURCE))
SCENE = bpy.context.scene
ATLAS, NORMAL_ATLAS = {'high': 2048, 'medium': 1024}, {'high': 1024, 'medium': 512}
SKIN, PLAIN, EYES, FLAT, CLOTH, GLOSS = 0, 2, 3, 4, 5, 6  # population_person.gdshader
AO_STRENGTH = 0.80

# name fragment: (class, roughness, texel density, High triangle ratio, Medium triangles, Low triangles)
RULES = [
    ('head_skin', (SKIN, 0.62, 3.0, 0.62, 1500, 320)),
    ('body_skin', (SKIN, 0.66, 1.5, 0.75, 1500, 230)),
    ('high-poly', (EYES, 0.60, 3.0, 0.40, 160, 28)),
    ('eyebrow', (PLAIN, 0.85, 2.0, 1.00, 90, 0)),
    ('beard', (PLAIN, 0.90, 2.0, 0.55, 700, 70)),
    ('moustache', (PLAIN, 0.90, 2.0, 0.55, 300, 30)),
    ('short0', (PLAIN, 0.80, 1.5, 0.90, 260, 40)),
    ('ponytail', (PLAIN, 0.75, 1.5, 0.80, 480, 60)),
    ('glasses_lens', (GLOSS, 0.12, 1.4, 1.00, 120, 16)),
    ('glasses', (GLOSS, 0.40, 0.9, 0.70, 260, 0)),
    ('headgear', (CLOTH, 0.90, 2.0, 0.50, 560, 110)),
    ('neck_strap', (FLAT, 0.75, 0.8, 0.60, 260, 34)),
    ('shoes', (PLAIN, 0.70, 0.9, 0.55, 420, 80)),
    ('rc_transmitter', (FLAT, 0.42, 1.2, 4200, 1500, 60)),
    ('suit', (CLOTH, 0.90, 1.0, 0.62, 1900, 330)),
    ('pants', (CLOTH, 0.90, 1.0, 0.62, 1100, 190)),
    ('shirt', (CLOTH, 0.90, 1.0, 0.45, 1500, 230)),
]


STARTED = time.time()


def step(name):
    print('STEP=%s %.1f s' % (name, time.time() - STARTED), flush=True)


def rule(obj):
    for word, values in RULES:
        if word in obj.name.lower():
            return values
    raise RuntimeError('no bake rule for ' + obj.name)


def meshes():
    return sorted((o for o in SCENE.objects if o.type == 'MESH'), key=lambda o: o.name)


def triangles(obj):
    return sum(len(p.vertices) - 2 for p in obj.data.polygons)


def apply_modifiers(obj):
    graph = bpy.context.evaluated_depsgraph_get()
    mesh = bpy.data.meshes.new_from_object(obj.evaluated_get(graph), preserve_all_data_layers=True, depsgraph=graph)
    obj.modifiers.clear()
    obj.data = mesh


def select(objects):
    bpy.ops.object.select_all(action='DESELECT')
    for obj in objects:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]


def split_head():
    """The face gets its own texture density, so the skin is cut in two below the collar line. The normals of the
    uncut surface are kept on both sides: no crease shows at the cut."""
    body = next(o for o in meshes() if 'human_export' in o.name.lower())
    eyes = next(o for o in meshes() if 'high-poly' in o.name.lower())
    eye_z = sum(v.co.z for v in eyes.data.vertices) / len(eyes.data.vertices)
    for name, keep_head in (('Head_skin', True), ('Body_skin', False)):
        mesh = bmesh.new()
        mesh.from_mesh(body.data)
        mesh.normal_update()
        layer = [mesh.verts.layers.float.new('n%d' % i) for i in range(3)]
        for vertex in mesh.verts:
            for i in range(3):
                vertex[layer[i]] = vertex.normal[i]
        drop = [f for f in mesh.faces if (f.calc_center_median().z > eye_z - 0.17) != keep_head]
        bmesh.ops.delete(mesh, geom=drop, context='FACES')
        data = body.data.copy()
        mesh.to_mesh(data)
        mesh.free()
        obj = bpy.data.objects.new(name, data)
        SCENE.collection.objects.link(obj)
    bpy.data.objects.remove(body, do_unlink=True)
    return eye_z


def pieces(mesh):
    """Connected groups of vertices."""
    left, out = set(mesh.verts), []
    while left:
        piece, stack = [], [left.pop()]
        while stack:
            vertex = stack.pop()
            piece.append(vertex)
            for edge in vertex.link_edges:
                other = edge.other_vert(vertex)
                if other in left:
                    left.remove(other)
                    stack.append(other)
        out.append(piece)
    return out


def remove_corneas():
    """Each eye is a ball inside a clear shell with the same UVs. The atlas has no clear parts, so the shell goes."""
    eyes = next(o for o in meshes() if 'high-poly' in o.name.lower())
    mesh = bmesh.new()
    mesh.from_mesh(eyes.data)
    parts, shells = pieces(mesh), []
    for left in (True, False):
        side = [p for p in parts if (sum(v.co.x for v in p) > 0) == left]
        if len(side) == 2:
            shells += max(side, key=lambda p: max(v.co.y for v in p))
    bmesh.ops.delete(mesh, geom=shells, context='VERTS')
    mesh.to_mesh(eyes.data)
    mesh.free()


def remove_hat_lining():
    """Reducing two layers 1.5 mm apart pushes one through the other: the smaller tiers keep the outside only."""
    crown = next((o for o in meshes() if 'headgear_crown' in o.name.lower()), None)
    if crown is None:
        return
    mesh = bmesh.new()
    mesh.from_mesh(crown.data)
    uv = mesh.loops.layers.uv['UVMap']  # finish_people.py put the lining two tiles aside
    inside = [f for f in mesh.faces if min(l[uv].uv.x for l in f.loops) > 1.5]
    bmesh.ops.delete(mesh, geom=inside, context='FACES')
    bmesh.ops.remove_doubles(mesh, verts=mesh.verts, dist=0.0002)  # the front seam would open
    mesh.to_mesh(crown.data)
    mesh.free()


def remove_unseen():
    """Delete faces from which no direction reaches open air: linings, covered hair, eyes behind dark lenses."""
    whole = bmesh.new()
    for obj in meshes():
        mesh = bmesh.new()
        mesh.from_mesh(obj.data)
        if any(w in obj.name.lower() for w in ('strap', 'glasses', 'headgear')):
            bmesh.ops.recalc_face_normals(mesh, faces=mesh.faces)
        # Triangles only: the centre of a bent quad lies under its own surface and would count as covered.
        if not is_radio(obj):
            bmesh.ops.triangulate(mesh, faces=mesh.faces)
        mesh.to_mesh(obj.data)
        mesh.free()
        whole.from_mesh(obj.data)
    tree = BVHTree.FromBMesh(whole)
    whole.free()
    rays = []
    for i in range(48):  # Fibonacci sphere
        z = 1 - (2 * i + 1) / 48
        a = i * math.pi * (3 - math.sqrt(5))
        rays.append(Vector((math.sqrt(1 - z * z) * math.cos(a), math.sqrt(1 - z * z) * math.sin(a), z)))
    removed = 0
    for obj in meshes():
        two_sided = any(w in obj.name.lower() for w in ('eyebrow', 'beard', 'moustache', 'short0', 'ponytail'))
        mesh = bmesh.new()
        mesh.from_mesh(obj.data)
        unseen = []
        for face in mesh.faces:
            centre, normal = face.calc_center_median(), face.normal
            seen = False
            for ray in rays:
                facing = ray.dot(normal)
                if facing < 0.05 and not (two_sided and facing < -0.05):
                    continue
                offset = normal * (0.0010 if facing > 0 else -0.0010)
                if ray.z > -0.75 and tree.ray_cast(centre + offset, ray, 2.5)[0] is None:
                    seen = True
                    break
            if not seen:
                unseen.append(face)
        # Keep a border of one face: a gap must never open beside something visible.
        dark = set(unseen)
        doomed = [f for f in unseen if all(n in dark for v in f.verts for n in v.link_faces)]
        removed += len(doomed)
        bmesh.ops.delete(mesh, geom=doomed, context='FACES')
        mesh.to_mesh(obj.data)
        mesh.free()
        if not obj.data.polygons:
            bpy.data.objects.remove(obj, do_unlink=True)
    print('UNSEEN_FACES=%d' % removed)


def is_radio(obj):
    return 'rc_transmitter' in obj.name.lower()


def simplify_radio(goal, smallest, weld):
    """Hard-edged parts tear under edge collapse. Drop pieces too small to see, then merge ever less flat neighbours."""
    for obj in [o for o in meshes() if is_radio(o)]:
        mesh = bmesh.new()
        mesh.from_mesh(obj.data)
        bmesh.ops.remove_doubles(mesh, verts=mesh.verts, dist=weld)
        small = []
        for piece in pieces(mesh):
            size = max(max(v.co[i] for v in piece) - min(v.co[i] for v in piece) for i in range(3))
            if size < smallest:
                small += piece
        bmesh.ops.delete(mesh, geom=small, context='VERTS')
        mesh.to_mesh(obj.data)
        mesh.free()
        if not obj.data.polygons:
            bpy.data.objects.remove(obj, do_unlink=True)
    for angle in (2, 5, 9, 14, 20, 27, 35, 45):
        parts = [o for o in meshes() if is_radio(o)]
        if sum(map(triangles, parts)) <= goal:
            break
        for obj in parts:
            mesh = bmesh.new()
            mesh.from_mesh(obj.data)
            bmesh.ops.dissolve_limit(mesh, angle_limit=math.radians(angle), verts=mesh.verts, edges=mesh.edges, use_dissolve_boundaries=False)
            mesh.to_mesh(obj.data)
            mesh.free()
    print('RADIO goal %d angle %d triangles %d' % (goal, angle, sum(map(triangles, [o for o in meshes() if is_radio(o)]))))


def radio_block():
    """Low: a plain box on the case's own axes; the thin handle, antenna and sticks are left out."""
    parts = [o for o in meshes() if is_radio(o)]
    case = max(parts, key=triangles)
    points = numpy.array([v.co for v in case.data.vertices])
    middle = numpy.median(points, axis=0)
    axes = numpy.linalg.svd(points - middle, full_matrices=False)[2]
    axes[2] = numpy.cross(axes[0], axes[1])
    along = (points - middle) @ axes.T
    low, high = numpy.percentile(along, 5, axis=0), numpy.percentile(along, 95, axis=0)
    mesh = bmesh.new()
    bmesh.ops.create_cube(mesh, size=1.0)
    for vertex in mesh.verts:
        vertex.co = Vector(middle + (low + (high - low) * (numpy.array(vertex.co) + 0.5)) @ axes)
    bmesh.ops.recalc_face_normals(mesh, faces=mesh.faces)
    data = bpy.data.meshes.new('radio_block')
    mesh.to_mesh(data)
    mesh.free()
    data.uv_layers.new(name='atlas')
    case.data = data
    case['plain'] = (0.62, 0.62, 0.60)
    for obj in parts:
        if obj is not case:
            bpy.data.objects.remove(obj, do_unlink=True)


def reduce_to(obj, ratio):
    if ratio >= 0.999:
        return
    modifier = obj.modifiers.new('reduce', 'DECIMATE')
    modifier.ratio = ratio
    apply_modifiers(obj)


def base_socket(material):
    for node in material.node_tree.nodes:
        if node.type == 'BSDF_PRINCIPLED':
            return node
    raise RuntimeError('no Principled shader in ' + material.name)


def layout():
    """One UV layer 'atlas' over all parts: equal density, weighted by part, packed together."""
    for obj in meshes():
        layers = obj.data.uv_layers
        source = layers.active or layers.new(name='UVMap')
        source.name = 'UVMap'  # one name, so that the parts can be joined for the bake
        layers['UVMap'].active_render = True
        atlas = layers.new(name='atlas')
        layers.active = atlas
        textured = any(n.type == 'TEX_IMAGE' for m in obj.data.materials for n in m.node_tree.nodes)
        if not textured:
            select([obj])
            bpy.ops.object.mode_set(mode='EDIT')
            bpy.ops.mesh.select_all(action='SELECT')
            bpy.ops.uv.smart_project(angle_limit=math.radians(66), island_margin=0.0)
            bpy.ops.object.mode_set(mode='OBJECT')
    everything = meshes()
    step('unwrapped')
    select(everything)
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.mesh.select_all(action='SELECT')
    bpy.ops.uv.select_all(action='SELECT')
    bpy.ops.uv.average_islands_scale()
    bpy.ops.object.mode_set(mode='OBJECT')
    for obj in everything:
        data = obj.data.uv_layers['atlas'].data
        uv = numpy.empty(len(data) * 2, dtype=numpy.float32)
        data.foreach_get('uv', uv)
        data.foreach_set('uv', uv * rule(obj)[2])
    select(everything)
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.mesh.select_all(action='SELECT')
    bpy.ops.uv.select_all(action='SELECT')
    bpy.ops.uv.pack_islands(rotate=True, scale=True, margin_method='FRACTION', margin=0.003, shape_method='AABB')
    bpy.ops.object.mode_set(mode='OBJECT')
    used, density = 0.0, {}
    for obj in everything:
        obj.data.calc_loop_triangles()
        uv = obj.data.uv_layers['atlas'].data
        flat = 0.0
        for t in obj.data.loop_triangles:
            a, b, c = (uv[i].uv for i in t.loops)
            flat += abs((b - a).cross(c - a)) / 2
        used += flat
        density[obj.name] = round(ATLAS['high'] * math.sqrt(flat / max(1e-9, sum(t.area for t in obj.data.loop_triangles))))
    print('ATLAS_USED=%.2f' % used, 'PIXELS_PER_METRE=' + json.dumps(density, sort_keys=True))


def bake_all():
    # Cycles bakes object by object: one joined copy takes seconds, forty parts take minutes.
    copies = []
    for obj in meshes():
        copy = obj.copy()
        copy.data = obj.data.copy()
        SCENE.collection.objects.link(copy)
        copies.append(copy)
        obj.hide_render = True
    select(copies)
    bpy.ops.object.join()
    joined = bpy.context.view_layer.objects.active
    joined.data.uv_layers.active = joined.data.uv_layers['atlas']
    joined.data.uv_layers['UVMap'].active_render = True
    SCENE.render.threads_mode = 'FIXED'
    SCENE.render.threads = 6
    SCENE.cycles.use_denoising = False
    step('joined')
    preferences = bpy.context.preferences.addons['cycles'].preferences
    for kind in ('OPTIX', 'CUDA'):
        try:
            preferences.compute_device_type = kind
            preferences.get_devices()
            if any(d.type == kind for d in preferences.devices):
                break
        except TypeError:
            continue
    for device in preferences.devices:
        device.use = device.type == preferences.compute_device_type
    SCENE.render.engine = 'CYCLES'
    SCENE.cycles.device = 'GPU'
    SCENE.world = SCENE.world or bpy.data.worlds.new('bake')
    SCENE.world.light_settings.distance = 0.30
    size = ATLAS['high']
    materials = set(joined.data.materials)
    targets = {}
    for name in ('colour', 'alpha', 'ao', 'normal', 'strands'):
        targets[name] = bpy.data.images.new('bake_' + name, size, size, alpha=False, float_buffer=name != 'colour')
        if name != 'colour':
            targets[name].colorspace_settings.name = 'Non-Color'
    wiring = {}
    for material in materials:
        tree = material.node_tree
        node = tree.nodes.new('ShaderNodeTexImage')
        shader = base_socket(material)
        base, alpha = shader.inputs['Base Color'], shader.inputs['Alpha']
        emission = tree.nodes.new('ShaderNodeEmission')
        output = next(n for n in tree.nodes if n.type == 'OUTPUT_MATERIAL' and n.is_active_output)
        wiring[material] = (tree, node, shader, base, alpha, emission, output, output.inputs['Surface'].links[0].from_socket)
        tree.nodes.active = node
    select([joined])
    def run(name, kind, samples):
        SCENE.cycles.samples = samples
        for tree, node, *_ in wiring.values():
            node.image = targets[name]
            tree.nodes.active = node
        bpy.ops.object.bake(type=kind, margin=6, margin_type='EXTEND', use_clear=True, uv_layer='atlas')
        step('bake ' + name)
        pixels = numpy.empty(size * size * 4, dtype=numpy.float32)
        targets[name].pixels.foreach_get(pixels)
        return pixels.reshape(size, size, 4)[::-1, :, :3].copy()
    result = {'normal': run('normal', 'NORMAL', 8), 'ao': run('ao', 'AO', 96)}
    for name in ('colour', 'alpha'):
        for tree, node, shader, base, alpha, emission, output, _ in wiring.values():
            socket = base if name == 'colour' else alpha
            for link in list(emission.inputs['Color'].links):
                tree.links.remove(link)
            if socket.links:
                tree.links.new(socket.links[0].from_socket, emission.inputs['Color'])
            else:
                value = socket.default_value
                emission.inputs['Color'].default_value = tuple(value) if name == 'colour' else (value, value, value, 1.0)
            tree.links.new(emission.outputs[0], output.inputs['Surface'])
        result[name] = run(name, 'EMIT', 4)
    for material, (tree, _, _, _, _, emission, *_) in wiring.items():
        for link in list(emission.inputs['Color'].links):
            tree.links.remove(link)
        value = 0.9 if 'eyebrow' in material.name.lower() else 0.6 * any(w in material.name.lower() for w in ('beard', 'moustache', 'short0', 'ponytail'))
        emission.inputs['Color'].default_value = (value, value, value, 1.0)
    # How far each part is spared from ambient occlusion.
    result['strands'] = run('strands', 'EMIT', 1)
    bpy.data.objects.remove(joined, do_unlink=True)
    return result


def write_png(path, pixels, alpha=None):
    height, width, _ = pixels.shape
    rgba = numpy.ones((height, width, 4), dtype=numpy.float32)
    rgba[..., :3] = numpy.clip(pixels, 0, 1)
    if alpha is not None:
        rgba[..., 3] = numpy.clip(alpha, 0, 1)
    image = bpy.data.images.new(path.stem, width, height, alpha=True, is_data=True)
    image.alpha_mode = 'CHANNEL_PACKED'
    image.pixels.foreach_set(rgba[::-1].reshape(-1))
    image.filepath_raw = str(path)
    image.file_format = 'PNG'
    image.save()
    bpy.data.images.remove(image)


def halve(pixels):
    h, w, c = pixels.shape
    return pixels.reshape(h // 2, 2, w // 2, 2, c).mean(axis=(1, 3))


def unit(pixels):
    vectors = pixels * 2 - 1
    vectors /= numpy.maximum(numpy.linalg.norm(vectors, axis=2, keepdims=True), 1e-6)
    return vectors * 0.5 + 0.5


def arrays(objects, uv_name='atlas'):
    """Welded render vertices of all parts: position, normal, uv, (class, roughness) and indices, in glTF axes."""
    out = {'p': [], 'n': [], 't': [], 'c': [], 'i': []}
    index = {}
    for obj in objects:
        klass, roughness = rule(obj)[:2]
        mesh = obj.data
        mesh.calc_loop_triangles()
        uv = mesh.uv_layers[uv_name].data
        kept = [mesh.attributes.get('n%d' % i) for i in range(3)]
        for triangle in mesh.loop_triangles:
            for loop, vertex in zip(triangle.loops, triangle.vertices):
                p = mesh.vertices[vertex].co
                if all(kept):
                    n = Vector([k.data[vertex].value for k in kept]).normalized()
                else:
                    n = mesh.corner_normals[loop].vector
                t = uv[loop].uv
                key = (obj.name, vertex, round(t.x, 5), round(t.y, 5), round(n.x, 2), round(n.y, 2), round(n.z, 2))
                if key not in index:
                    index[key] = len(out['p'])
                    out['p'].append((p.x, p.z, -p.y))
                    out['n'].append((n.x, n.z, -n.y))
                    out['t'].append((t.x, 1 - t.y))
                    out['c'].append((float(klass), roughness))
                out['i'].append(index[key])
    return out


def write_gltf(tier, data):
    blobs, views, accessors = [], [], []
    def add(values, kind, component, dtype, target):
        raw = numpy.asarray(values, dtype=dtype)
        views.append({'buffer': 0, 'byteOffset': sum(map(len, blobs)), 'byteLength': raw.nbytes, 'target': target})
        blobs.append(raw.tobytes())
        accessor = {'bufferView': len(views) - 1, 'componentType': component, 'count': len(raw), 'type': kind}
        if len(accessors) == 0:
            accessor['min'], accessor['max'] = raw.min(axis=0).tolist(), raw.max(axis=0).tolist()
        accessors.append(accessor)
        return len(accessors) - 1
    attributes = {'POSITION': add(data['p'], 'VEC3', 5126, '<f4', 34962), 'NORMAL': add(data['n'], 'VEC3', 5126, '<f4', 34962),
                  'TEXCOORD_0': add(data['t'], 'VEC2', 5126, '<f4', 34962), 'TEXCOORD_1': add(data['c'], 'VEC2', 5126, '<f4', 34962)}
    indices = add(data['i'], 'SCALAR', 5125, '<u4', 34963)
    stem = '%s_%s' % (NAME, tier)
    (OUT / (stem + '.bin')).write_bytes(b''.join(blobs))
    document = {
        'asset': {'version': '2.0', 'generator': 'OpenRC bake_people.py (SC-HUM-14)'}, 'scene': 0, 'scenes': [{'nodes': [0]}],
        'nodes': [{'name': 'Human_atlas', 'mesh': 0}],
        'meshes': [{'name': 'Human_atlas', 'primitives': [{'attributes': attributes, 'indices': indices, 'material': 0}]}],
        'materials': [{'name': 'Human.atlas', 'doubleSided': True, 'alphaMode': 'BLEND', 'normalTexture': {'index': 1},
                       'pbrMetallicRoughness': {'baseColorTexture': {'index': 0}, 'metallicFactor': 0.0, 'roughnessFactor': 1.0}}],
        'textures': [{'source': 0, 'sampler': 0}, {'source': 1, 'sampler': 0}], 'samplers': [{'magFilter': 9729, 'minFilter': 9987}],
        'images': [{'uri': stem + '_diffuse.png'}, {'uri': stem + '_normal.png'}],
        'buffers': [{'uri': stem + '.bin', 'byteLength': sum(map(len, blobs))}], 'bufferViews': views, 'accessors': accessors}
    (OUT / (stem + '.gltf')).write_text(json.dumps(document, indent=1, sort_keys=True))
    print('TIER=%s triangles %d vertices %d' % (stem, len(data['i']) // 3, len(data['p'])))


def write_low(objects, colour):
    """Unindexed triangles with one colour per corner, in glTF axes; face centres pick the colour away from seams."""
    size = colour.shape[0]
    soft = halve(halve(halve(colour)))
    pos, nrm, col = [], [], []
    for obj in objects:
        mesh = obj.data
        mesh.calc_loop_triangles()
        uv = mesh.uv_layers['atlas'].data
        for triangle in mesh.loop_triangles:
            corner = [uv[l].uv for l in triangle.loops]
            middle = (corner[0] + corner[1] + corner[2]) / 3
            for loop, vertex, t in zip(triangle.loops, triangle.vertices, corner):
                p, n = mesh.vertices[vertex].co, mesh.corner_normals[loop].vector
                t = t.lerp(middle, 0.35)
                x, y = min(size // 8 - 1, int(t.x * size / 8)), min(size // 8 - 1, int((1 - t.y) * size / 8))
                pos += [round(p.x, 4), round(p.z, 4), round(-p.y, 4)]
                nrm += [round(n.x, 3), round(n.z, 3), round(-n.y, 3)]
                col += [round(float(c), 3) for c in (obj['plain'] if 'plain' in obj else soft[y, x])]
    (OUT / (NAME + '_low.json')).write_text(json.dumps({'pos': pos, 'nrm': nrm, 'col': col}))
    print('TIER=%s_low triangles %d' % (NAME, len(pos) // 9))


for obj in [o for o in meshes() if 'eyelash' in o.name.lower()]:
    bpy.data.objects.remove(obj, do_unlink=True)  # thinner than a pixel; alpha scissor turns them into black bars
split_head()
step('split')
remove_corneas()
remove_unseen()
step('unseen')
for obj in meshes():
    if not is_radio(obj):
        reduce_to(obj, rule(obj)[3])
PILOT = any(is_radio(o) for o in meshes())
if PILOT:
    simplify_radio(4200, 0.002, 0.0008)
step('reduced')
layout()
step('layout')
maps = bake_all()
step('baked')
# Hair cards lie a millimetre above the skin, which would count as deep shade: they get a light touch only.
strength = AO_STRENGTH * (1 - maps['strands'].mean(axis=2, keepdims=True))
shade = 1 - strength * (1 - maps['ao'].mean(axis=2, keepdims=True))
colour = maps['colour'] * shade
alpha = maps['alpha'][..., 0]
normal = halve(maps['normal'])
for tier in ('high', 'medium') if PILOT else ('medium',):
    write_png(OUT / ('%s_%s_diffuse.png' % (NAME, tier)), colour if tier == 'high' else halve(colour), alpha if tier == 'high' else halve(alpha[..., None])[..., 0])
    write_png(OUT / ('%s_%s_normal.png' % (NAME, tier)), unit(normal if tier == 'high' else halve(normal)))
if PILOT:
    write_gltf('high', arrays(meshes()))
bpy.ops.wm.save_as_mainfile(filepath=str(OUT / (NAME + '_baked.blend')))
for column, tier in ((4, 'medium'), (5, 'low')):
    if tier == 'medium':
        remove_hat_lining()
        if PILOT:
            simplify_radio(2000, 0.004, 0.0018)
    elif PILOT:
        radio_block()
    for obj in [o for o in meshes() if not is_radio(o)]:
        goal = rule(obj)[column]
        group = [o for o in meshes() if rule(o) is rule(obj)]
        if goal == 0:
            obj['drop'] = True
        else:
            obj['ratio'] = goal / max(1, sum(map(triangles, group)))
    for obj in meshes():
        if obj.get('drop'):
            bpy.data.objects.remove(obj, do_unlink=True)
        else:
            reduce_to(obj, min(1.0, obj.get('ratio', 1.0)))
    print('PARTS %s' % tier, json.dumps({o.name: triangles(o) for o in meshes()}))
    if tier == 'medium':
        write_gltf('medium', arrays(meshes()))
    else:
        write_low(meshes(), colour)
