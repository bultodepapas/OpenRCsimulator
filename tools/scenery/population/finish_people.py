"""SC-HUM-14 stage 2: dress and shape one full-detail person (Blender 5.2.2).

    blender --background --factory-startup --python finish_people.py -- SPEC.json person_<id>_<pose>_full.blend OUT_shaped.blend

Input: the frozen meshes of generate_people.py with an outfits/*.json spec. Frame: metres, Z up, the person faces +Y,
feet at Z = 0. This stage drapes the clothes with a cloth simulation, removes skin hidden under them, models the
headgear and sunglasses around the person's own skull and grades the materials. bake_people.py then bakes and exports.
"""
import json
import math
import sys
from pathlib import Path

import bmesh
import bpy
import numpy
from mathutils import Matrix, Quaternion, Vector
from mathutils.bvhtree import BVHTree

SPEC_PATH, SOURCE, OUTPUT = (Path(a).resolve() for a in sys.argv[sys.argv.index('--') + 1:][:3])
SPEC = json.loads(SPEC_PATH.read_text())
bpy.ops.wm.open_mainfile(filepath=str(SOURCE))
SCENE = bpy.context.scene


def parts(*words):
    return [o for o in SCENE.objects if o.type == 'MESH' and any(w in o.name.lower() for w in words)]


def one(*words):
    found = parts(*words)
    if len(found) != 1:
        raise RuntimeError('expected one part for %s, found %s' % (words, [o.name for o in found]))
    return found[0]


def coords(obj):
    out = numpy.empty(len(obj.data.vertices) * 3, dtype=numpy.float64)
    obj.data.vertices.foreach_get('co', out)
    return out.reshape(-1, 3)


def set_coords(obj, points):
    obj.data.vertices.foreach_set('co', numpy.asarray(points, dtype=numpy.float32).reshape(-1))
    obj.data.update()


def tree_of(*objects):
    mesh = bmesh.new()
    for obj in objects:
        mesh.from_mesh(obj.data)
    tree = BVHTree.FromBMesh(mesh)
    mesh.free()
    return tree


def smoothstep(a, b, x):
    t = numpy.clip((numpy.asarray(x) - a) / (b - a), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def activate(obj):
    bpy.ops.object.select_all(action='DESELECT')
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj


def apply_modifiers(obj):
    graph = bpy.context.evaluated_depsgraph_get()
    mesh = bpy.data.meshes.new_from_object(obj.evaluated_get(graph), preserve_all_data_layers=True, depsgraph=graph)
    obj.modifiers.clear()
    obj.data = mesh


def new_object(name, vertices, faces, material, uvs=None, smooth=True):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata([tuple(v) for v in vertices], [], faces)
    mesh.update()
    layer = mesh.uv_layers.new(name='UVMap')
    if uvs is not None:
        for loop in mesh.loops:
            layer.data[loop.index].uv = uvs[loop.vertex_index]
    mesh.materials.append(material)
    mesh.polygons.foreach_set('use_smooth', [smooth] * len(mesh.polygons))
    obj = bpy.data.objects.new(name, mesh)
    SCENE.collection.objects.link(obj)
    return obj


BODY = one('human_export')
EYES = one('high-poly')
EYE = coords(EYES)
EYE_Z = float((EYE[:, 2].min() + EYE[:, 2].max()) / 2)
EYE_X = float((EYE[:, 0].min() + EYE[:, 0].max()) / 2)
EYE_FRONT = float(EYE[:, 1].max())
EYE_HALF = float(EYE[:, 0].max() - EYE_X) - 0.012  # half the distance between the pupils (12 mm eyeball radius)
RADIO = parts('rc_transmitter')
SEATED = '_seated_' in SOURCE.name
GARMENTS = [o for o in SCENE.objects if o.type == 'MESH' and any(w in o.name.lower() for w in ('shirt', 'pants', 'suit', 'polo'))]
BODY_TREE = tree_of(BODY)
FORM = bpy.data.objects['Body_form']  # the complete body, also under the clothes; removed once they fit
FORM_TREE = tree_of(FORM)
BODY_Y = float(numpy.median(coords(BODY)[:, 1]))


# --- Clothes -----------------------------------------------------------------------------------------------------
def drape(obj, settings):
    """Let a garment settle under gravity with a little spare cloth: real folds instead of an inflated shell.
    The seams, collar and waistband are pinned. SIMPLE subdivision keeps the source vertices first."""
    activate(obj)
    welded = bmesh.new()  # source garments split their vertices along seams
    welded.from_mesh(obj.data)
    bmesh.ops.remove_doubles(welded, verts=welded.verts, dist=0.0006)
    welded.to_mesh(obj.data)
    welded.free()
    points = coords(obj)
    top, low = points[:, 2].max(), points[:, 2].min()
    pin = obj.vertex_groups.new(name='pin')
    if settings['kind'] == 'collar':
        # Only the neckline holds: the shoulders and sleeves settle on the body instead of standing off like padding.
        neck = numpy.median(points[points[:, 2] > top - 0.03][:, :2], axis=0)
        away = numpy.linalg.norm(points[:, :2] - neck, axis=1)
        wide = settings.get('collar_m', 0.085)
        weight = (1.0 - smoothstep(wide, wide + 0.04, away)) * smoothstep(top - 0.16, top - 0.10, points[:, 2])
        if 'placket_m' in settings:  # the buttoned strip is layered cloth: it hangs from the collar as one piece
            strip = (1.0 - smoothstep(0.035, 0.065, numpy.abs(points[:, 0] - neck[0]))) * (points[:, 1] > neck[1])
            weight = numpy.maximum(weight, strip * smoothstep(top - settings['placket_m'] - 0.05, top - settings['placket_m'], points[:, 2]))
        if SEATED:  # a hem folded over the lap and the seat keeps its modelled shape
            weight = numpy.maximum(weight, 1.0 - smoothstep(low + 0.18, low + 0.28, points[:, 2]))
        if 'tucked_at' in settings:  # share of the eye height
            weight = numpy.maximum(weight, 1.0 - smoothstep(settings['tucked_at'] * EYE_Z, settings['tucked_at'] * EYE_Z + 0.08, points[:, 2]))
    elif settings['kind'] == 'shirt':
        weight = smoothstep(top - 0.20, top - 0.07, points[:, 2])
    else:
        weight = numpy.maximum(smoothstep(top - 0.10, top - 0.03, points[:, 2]), 1.0 - smoothstep(low + 0.01, low + 0.04, points[:, 2]))
    for index, value in enumerate(weight):
        pin.add([index], float(value), 'REPLACE')
    # Collars and plackets are layered cloth: move those with the pinned part, never through each other.
    level = obj.modifiers.new('fine', 'SUBSURF')
    level.subdivision_type = 'SIMPLE' if settings.get('simple') else 'CATMULL_CLARK'
    level.levels = level.render_levels = settings.get('levels', 1)
    bpy.context.view_layer.update()
    rest_mesh = obj.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh()
    rest = numpy.array([v.co for v in rest_mesh.vertices])
    held = islands_with(rest_mesh, rest, lambda p: p[:, 2] > top - 0.07)
    cloth = obj.modifiers.new('cloth', 'CLOTH')
    s = cloth.settings
    s.quality = 6
    s.mass = 0.25
    s.tension_stiffness = s.compression_stiffness = 14.0
    s.shear_stiffness = 5.0
    s.bending_stiffness = settings.get('bending', 0.35)
    s.air_damping = 3.0
    s.shrink_min = -settings.get('spare', 0.05)  # negative shrink = longer rest lengths = spare cloth
    s.vertex_group_mass = 'pin'
    s.pin_stiffness = 1.0
    c = cloth.collision_settings
    c.use_collision = True
    c.distance_min = 0.003
    c.collision_quality = 3
    c.use_self_collision = False
    frames = settings.get('frames', 36)
    cloth.point_cache.frame_start, cloth.point_cache.frame_end = 1, frames
    SCENE.frame_start, SCENE.frame_end = 1, frames
    for frame in range(1, frames + 1):
        SCENE.frame_set(frame)
    apply_modifiers(obj)
    obj.vertex_groups.clear()
    after = coords(obj)
    if not held.all():
        # Loose pieces (buttons, cuffs, plackets) have no pinned vertex: they ride on the nearest simulated cloth.
        from mathutils.kdtree import KDTree
        anchors = KDTree(int(held.sum()))
        for index in numpy.nonzero(held)[0]:
            anchors.insert(rest[index], int(index))
        anchors.balance()
        for index in numpy.nonzero(~held)[0]:
            near = anchors.find_n(rest[index], 4)
            weights = [1.0 / (d + 0.002) for _, _, d in near]
            after[index] = rest[index] + sum(w * (after[i] - rest[i]) for w, (_, i, _) in zip(weights, near)) / sum(weights)
        set_coords(obj, after)
    print('LOOSE_VERTICES=%s:%d' % (obj.name, int((~held).sum())))
    print('DRAPE=' + json.dumps({'part': obj.name, 'vertices': len(after), 'moved_mm': round(float(
        numpy.linalg.norm(after - rest, axis=1).mean() * 1000), 1)}))


def islands_with(mesh, points, test):
    """True for every vertex whose connected piece has at least one vertex passing `test`."""
    parent = list(range(len(points)))
    def find(i):
        while parent[i] != i:
            parent[i] = parent[parent[i]]
            i = parent[i]
        return i
    for edge in mesh.edges:
        a, b = find(edge.vertices[0]), find(edge.vertices[1])
        if a != b:
            parent[a] = b
    roots = numpy.array([find(i) for i in range(len(points))])
    return numpy.isin(roots, numpy.unique(roots[test(points)]))


def split_suit(obj, keep):
    """Separate a CC0 suit into its shirt and trousers pieces, each with its own material so they can be dyed
    apart, refine the coarse trousers and keep only the pieces named in `keep` ('top', 'bottom')."""
    points = coords(obj)
    is_top = islands_with(obj.data, points, lambda p: p[:, 2] > EYE_Z * 0.75)
    for name, mask in (('top', is_top), ('bottom', ~is_top)):
        if name not in keep:
            continue
        if not mask.any():
            raise RuntimeError('no separate %s in %s' % (name, obj.name))
        mesh = bmesh.new()
        mesh.from_mesh(obj.data)
        mesh.verts.ensure_lookup_table()
        bmesh.ops.delete(mesh, geom=[mesh.verts[i] for i in numpy.nonzero(~mask)[0]], context='VERTS')
        data = obj.data.copy()
        mesh.to_mesh(data)
        mesh.free()
        piece = bpy.data.objects.new('Suit_' + name, data)
        SCENE.collection.objects.link(piece)
        mat = data.materials[0].copy()
        mat.name = 'Pilot.cloth.' + name
        data.materials[0] = mat
        for node in mat.node_tree.nodes:
            if node.type == 'TEX_IMAGE' and node.image:
                node.image = node.image.copy()
        if name == 'bottom':
            fine = piece.modifiers.new('fine', 'SUBSURF')
            fine.levels = fine.render_levels = 1
            apply_modifiers(piece)
    bpy.data.objects.remove(obj, do_unlink=True)


def rebuild_strap(spec_width=0.020, thickness=0.0018, lift=0.0035):
    """Lay the generator's neck strap over the finished clothes: always on the outermost cloth layer (over the
    collar), smoothed so that it bridges small folds as webbing does. Source rings hold four vertices each."""
    strap = one('strap')
    rings = coords(strap).reshape(-1, 4, 3).mean(axis=1)
    count = len(rings) - 7  # the last seven rings are the straight strap to the transmitter
    loop, hook = rings[:count], Vector(rings[-1])
    tree = tree_of(*GARMENTS)
    axis = Vector((EYE_X, float(loop[:, 1].mean()), 0.0))
    def outward(p):
        flat = Vector((p.x - axis.x, p.y - axis.y, 0.0)).normalized()
        return (flat * 0.8 + Vector((0, 0, 0.6))).normalized()
    def settle(p):
        n = outward(p)
        hit = tree.ray_cast(p + n * 0.07, -n, 0.14)
        return (hit[0] + n * lift) if hit[0] is not None else p
    path = [settle(Vector(p)) for p in loop]
    for _ in range(4):
        for _ in range(5):
            path = [(path[i - 1] + path[i] * 2 + path[(i + 1) % count]) / 4 for i in range(count)]
        lifted = []
        for p in path:
            q = settle(p)
            lifted.append(q if (q - p).dot(outward(p)) > 0 else p)
        path = lifted
    start = path[0]
    tail = [start.lerp(hook, i / 12) + Vector((0, 0.002 * math.sin(math.pi * i / 12), 0)) for i in range(13)]
    for i, p in enumerate(tail[:-1]):
        q = settle(p)
        if (q - p).y > 0 and (q - p).length < 0.05:
            tail[i] = Vector((p.x, q.y + 0.002, p.z))
    vertices, faces, uvs = [], [], []
    def ribbon(line, closed):
        base, n = len(vertices), len(line)
        for i, p in enumerate(line):
            tangent = (line[(i + 1) % n if closed or i + 1 < n else i] - line[i - 1 if closed or i else i]).normalized()
            face = outward(p) if closed else Vector((0, 1, 0))
            side = tangent.cross(face).normalized()
            face = side.cross(tangent).normalized()
            for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
                vertices.append(p + side * a * spec_width / 2 + face * b * thickness / 2)
                uvs.append((0.5 + a * 0.5, i / n))
        for i in range(n if closed else n - 1):
            a, b = base + i * 4, base + ((i + 1) % n) * 4
            faces.extend((a + k, a + (k + 1) % 4, b + (k + 1) % 4, b + k) for k in range(4))
    ribbon(path, True)
    ribbon(tail, False)
    webbing = weave(256, 64, '#1c1d20', 6.0, 21)
    webbing[:, 6:9] *= 1.5
    webbing[:, -9:-6] *= 1.5
    bpy.data.objects.remove(strap, do_unlink=True)
    new_object('Neck_strap', vertices, faces, material('Pilot.rigid.strap', (1, 1, 1), 0.75, image_from('strap', webbing)), uvs, smooth=False)


def soften_face(amount):
    """A relaxed, slightly friendly mouth: lift and widen the corners by `amount` metres."""
    points = coords(BODY)
    front = points[(numpy.abs(points[:, 0] - EYE_X) < 0.01) & (points[:, 2] < EYE_Z - 0.03) & (points[:, 2] > EYE_Z - 0.11)]
    mouth_z = SPEC.get('mouth_below_eyes_m', 0.071)
    for sign in (-1, 1):
        centre = numpy.array([EYE_X + sign * 0.026, front[:, 1].max() - 0.018, EYE_Z - mouth_z])
        d = numpy.linalg.norm((points - centre) * numpy.array([1.0, 0.6, 1.3]), axis=1)
        w = numpy.exp(-(d / 0.013) ** 2)
        points[:, 2] += amount * w
        points[:, 0] += sign * 0.4 * amount * w
        cheek = centre + numpy.array([sign * 0.018, -0.012, 0.030])
        w = numpy.exp(-(numpy.linalg.norm(points - cheek, axis=1) / 0.018) ** 2)
        points[:, 1] += 0.5 * amount * w
        points[:, 2] += 0.4 * amount * w
    set_coords(BODY, points)


def trim_beard(obj, length):
    """Comb a long beard down to `length` metres from the skin: each strand point moves in, keeping its order."""
    points = coords(obj)
    chin = EYE_Z - 0.112
    below = numpy.maximum(0.0, chin - points[:, 2])  # the hanging tip gathers under the chin, not on the neck
    points[:, 2] = numpy.where(below > 0, chin - length * (1 - numpy.exp(-below / 0.03)), points[:, 2])
    for i, p in enumerate(points):
        location, normal, _, _ = BODY_TREE.find_nearest(Vector(p))
        away = Vector(p) - location
        distance = away.length
        if distance > length * 0.5:
            reach = length * (0.5 + 0.5 * (1 - math.exp(-(distance / length - 0.5))))
            points[i] = location + away.normalized() * reach
    set_coords(obj, points)


def push_out(obj, tree, gap):
    """Move cloth that ended up at or under the surface below it back outside, as one smooth bulge: every vertex
    also takes the correction of its neighbourhood, so hems and buttons travel with the cloth around them."""
    from mathutils.kdtree import KDTree
    points = coords(obj)
    shift = numpy.zeros_like(points)
    for i, p in enumerate(points):
        location, normal, _, _ = tree.find_nearest(Vector(p), 0.04)
        if location is not None:
            depth = (Vector(p) - location).dot(normal)
            if depth < gap:
                shift[i] = normal * (gap - depth)
    moved = int((numpy.abs(shift).sum(axis=1) > 0).sum())
    if moved:
        near = KDTree(len(points))
        for i, p in enumerate(points):
            near.insert(p, i)
        near.balance()
        size = numpy.linalg.norm(shift, axis=1)
        out = shift.copy()
        for i, p in enumerate(points):
            around = near.find_range(p, 0.030)
            strongest = max(size[k] * (1 - (d / 0.030) ** 2) for _, k, d in around)
            if strongest > size[i]:
                pull = sum((shift[k] * (1 - d / 0.030) for _, k, d in around), numpy.zeros(3))
                length = numpy.linalg.norm(pull)
                if length > 1e-9:
                    out[i] = pull / length * strongest
        points += out
    set_coords(obj, points)
    return moved


def spread_shift(points, shift, radius):
    """Blend a correction into its neighbourhood, so that seams, hems and buttons travel with the cloth around them."""
    from mathutils.kdtree import KDTree
    near = KDTree(len(points))
    for i, p in enumerate(points):
        near.insert(p, i)
    near.balance()
    out = numpy.zeros_like(shift)
    for i, p in enumerate(points):
        around = near.find_range(p, radius)
        weights = numpy.array([(1 - (d / radius) ** 2) ** 2 for _, _, d in around])
        out[i] = (shift[[k for _, k, _ in around]] * weights[:, None]).sum(0) / weights.sum()
    return out


def hang_over(shirt, trousers, gap):
    """An untucked hem hangs outside the waistband all round. Nearest-point tests miss pockets and belts, so this
    compares distances from the body's axis; trousers well above the hem are never seen and go."""
    points, below = coords(shirt), coords(trousers)
    axis = numpy.array([numpy.median(below[below[:, 2] > below[:, 2].max() - 0.12][:, k]) for k in (0, 1)])
    tree = tree_of(trousers)
    hem = points[:, 2].min()
    shift = numpy.zeros_like(points)
    for i, p in enumerate(points):
        flat = p[:2] - axis
        radius = numpy.linalg.norm(flat)
        if p[2] > hem + 0.16 or radius < 0.03 or radius > 0.30:
            continue
        way = Vector((*(flat / radius), 0.0))
        hit = tree.ray_cast(Vector((*axis, p[2])) + way * 0.35, -way, 0.35)[0]
        if hit is not None:
            short = (hit.xy - Vector(axis)).length + gap - radius
            if short > 0.0:
                shift[i] = way * short
    out = spread_shift(points, shift, 0.025)
    size, need = numpy.linalg.norm(out, axis=1), numpy.linalg.norm(shift, axis=1)
    out = numpy.where((size < need)[:, None], shift, out)
    set_coords(shirt, points + out)
    mesh = bmesh.new()
    mesh.from_mesh(trousers.data)
    cover = tree_of(shirt)
    unseen = [v for v in mesh.verts if v.co.z > hem + 0.05
              and cover.ray_cast(Vector((*axis, v.co.z)), (Vector((v.co.x, v.co.y, 0)) - Vector((*axis, 0))).normalized(), 0.35)[0] is not None
              and cover.ray_cast(Vector((v.co.x, v.co.y, v.co.z - 0.045)), (Vector((v.co.x, v.co.y, 0)) - Vector((*axis, 0))).normalized(), 0.2)[0] is not None]
    count = len(unseen)
    bmesh.ops.delete(mesh, geom=unseen, context='VERTS')
    mesh.to_mesh(trousers.data)
    mesh.free()
    print('HUNG_OVER=%s:%.1f mm at most, %d hidden vertices removed' % (shirt.name, need.max() * 1000, count))


def under_cloth(tree, vertex, reach):
    """Is there cloth over this skin that faces the same way? Cloth facing the skin belongs to another part of the body:
    counting it once deleted the inner arms beside the shirt."""
    n, start, left = vertex.normal, vertex.co - vertex.normal * 0.012, reach
    while left > 0.0:
        hit, normal, _, distance = tree.ray_cast(start, n, left)
        if hit is None:
            return False
        if normal.dot(n) > 0.0:
            return True
        start, left = hit + n * 0.0005, left - distance - 0.0005
    return False


def remove_hidden_skin():
    """Delete skin that clothes cover, keeping a margin at every opening (collar, sleeves, ankles)."""
    cover = tree_of(*GARMENTS, *parts('shoes'))
    margin = 0.025 if RADIO else 0.045  # undraped sleeves stand wider open
    mesh = bmesh.new()
    mesh.from_mesh(BODY.data)
    mesh.verts.ensure_lookup_table()
    hidden = []
    for vertex in mesh.verts:
        if vertex.co.z > EYE_Z - 0.29:  # an open collar shows the whole neck and upper chest
            hidden.append(False)
            continue
        hidden.append(under_cloth(cover, vertex, 0.075))
    # Erode: a vertex goes only when everything within the margin is hidden too.
    keep = [v.co for v, h in zip(mesh.verts, hidden) if not h]
    from mathutils.kdtree import KDTree
    visible = KDTree(len(keep))
    for i, co in enumerate(keep):
        visible.insert(co, i)
    visible.balance()
    doomed = [v for v, h in zip(mesh.verts, hidden) if h and visible.find(v.co)[2] > margin]
    count = len(doomed)
    bmesh.ops.delete(mesh, geom=doomed, context='VERTS')
    # Skin left under the margin sinks 3 mm so that it can never show through a fold.
    mesh.verts.ensure_lookup_table()
    mesh.normal_update()
    for vertex in mesh.verts:
        if vertex.co.z < EYE_Z - 0.16 and under_cloth(cover, vertex, 0.03):
            vertex.co -= vertex.normal * 0.004
    mesh.to_mesh(BODY.data)
    mesh.free()
    print('HIDDEN_SKIN=%d of %d vertices' % (count, len(hidden)))


# --- Materials ---------------------------------------------------------------------------------------------------
def material(name, colour, roughness=0.8, texture=None):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    shader = mat.node_tree.nodes['Principled BSDF']
    shader.inputs['Base Color'].default_value = (*colour, 1.0)
    shader.inputs['Roughness'].default_value = roughness
    if texture is not None:
        node = mat.node_tree.nodes.new('ShaderNodeTexImage')
        node.image = texture
        mat.node_tree.links.new(node.outputs['Color'], shader.inputs['Base Color'])
    return mat


def image_from(name, rgb):
    """Pack a (rows from the top, columns, 3) float sRGB array as a Blender image."""
    height, width, _ = rgb.shape
    image = bpy.data.images.new(name, width, height)
    rgba = numpy.ones((height, width, 4), dtype=numpy.float32)
    rgba[..., :3] = numpy.clip(rgb, 0, 1)
    image.pixels.foreach_set(rgba[::-1].reshape(-1))
    image.pack()
    return image


def linear(hex_colour):
    c = numpy.array([int(hex_colour[i:i + 2], 16) / 255 for i in (1, 3, 5)])
    return numpy.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


def srgb(hex_colour):
    return numpy.array([int(hex_colour[i:i + 2], 16) / 255 for i in (1, 3, 5)])


def base_image(obj):
    for slot in obj.material_slots:
        for node in slot.material.node_tree.nodes:
            if node.type == 'TEX_IMAGE' and node.image and node.outputs['Color'].links \
                    and any(link.to_node.type != 'NORMAL_MAP' for link in node.outputs['Color'].links):
                return node.image
    raise RuntimeError('no base texture on ' + obj.name)


def edit_image(image, function):
    width, height = image.size
    pixels = numpy.empty(width * height * 4, dtype=numpy.float32)
    image.pixels.foreach_get(pixels)
    rgba = pixels.reshape(height, width, 4)
    rgba[..., :3] = numpy.clip(function(rgba[..., :3], rgba[..., 3]), 0, 1)
    image.pixels.foreach_set(rgba.reshape(-1))
    image.update()
    image.pack()


def dye(obj, hex_colour, keep=0.0):
    """Recolour cloth, keeping its own light and dark detail."""
    target = srgb(hex_colour)
    def change(rgb, alpha):
        value = rgb.mean(axis=2, keepdims=True)
        mean = float(value[alpha > 0.5].mean())
        if 'eyebrow' in obj.name.lower():  # dark strands carry their shape in the alpha only
            return numpy.ones_like(rgb) * target
        return keep * rgb + (1 - keep) * target * (1 + 0.9 * (value / mean - 1))
    edit_image(base_image(obj), change)


def reweave(obj, hex_colour):
    """Give a garment plain knitted cloth instead of its printed texture; its folds stay in the normal map."""
    image = image_from('knit_' + obj.name, weave(1024, 1024, hex_colour, 3.0, 17))
    for node in obj.data.materials[0].node_tree.nodes:
        if node.type == 'TEX_IMAGE' and node.outputs['Color'].links and all(l.to_node.type != 'NORMAL_MAP' for l in node.outputs['Color'].links):
            node.image = image


def tan_skin(strength, tone):
    """Outdoor skin: a warm tone over the studio-pale CC0 texture."""
    tint = numpy.array(tone)
    def change(rgb, _alpha):
        graded = rgb * tint
        graded = graded.mean(axis=2, keepdims=True) * 0.18 + graded * 0.82  # the CC0 skins are over-saturated in daylight
        return rgb * (1 - strength) + strength * graded
    edit_image(base_image(BODY), change)


# --- Headgear ----------------------------------------------------------------------------------------------------
CROWN_COLUMNS, CROWN_ROWS = 72, 14


def skull_radius(centre, direction):
    hit = BODY_TREE.ray_cast(centre, direction, 0.3)  # from the inside: the ears stay outside
    return hit[3] if hit[0] is not None else 0.10


def turn_everything(turn):
    """Rotate the scene about the eyes and measure the head again. Returns the rotation that undoes it."""
    global EYE_Z, EYE_X, EYE_FRONT, EYE_HALF, BODY_TREE
    pivot = Vector((EYE_X, EYE_FRONT, EYE_Z))
    matrix = Matrix.Translation(pivot) @ turn.to_matrix().to_4x4() @ Matrix.Translation(-pivot)
    for obj in SCENE.objects:
        obj.data.transform(matrix)
    eye = coords(EYES)
    EYE_Z, EYE_X = float((eye[:, 2].min() + eye[:, 2].max()) / 2), float((eye[:, 0].min() + eye[:, 0].max()) / 2)
    EYE_FRONT, EYE_HALF = float(eye[:, 1].max()), float(eye[:, 0].max() - EYE_X) - 0.012
    BODY_TREE = tree_of(BODY)
    return turn.inverted()


def build_crown(style):
    """A shell around this skull. Returns the vertex grid [row][column] from the rim (row 0) to the top."""
    head = coords(BODY)
    head = head[head[:, 2] > EYE_Z]
    centre = Vector((EYE_X, float((head[:, 1].min() + head[:, 1].max()) / 2), EYE_Z + 0.035))
    radii = numpy.zeros((CROWN_ROWS + 1, CROWN_COLUMNS))
    directions = []
    for row in range(CROWN_ROWS + 1):
        t = row / CROWN_ROWS
        line = []
        for column in range(CROWN_COLUMNS):
            phi = 2 * math.pi * column / CROWN_COLUMNS  # 0 = front (+Y)
            rim_z = EYE_Z + style['rim'][0] + style['rim'][1] * math.cos(phi)
            flat = Vector((math.sin(phi), math.cos(phi), 0.0))
            rim = skull_radius(Vector((centre.x, centre.y, rim_z)), flat)
            elevation = math.atan2(rim_z - centre.z, rim)
            angle = elevation + (math.pi / 2 - elevation) * t
            direction = flat * math.cos(angle) + Vector((0, 0, math.sin(angle)))
            radii[row, column] = skull_radius(centre, direction) + 0.0075 + style['lift'] * math.sin(math.pi / 2 * min(1.0, t * 1.6)) \
                + style['front'] * max(0.0, math.cos(phi)) ** 1.5 * math.sin(math.pi * min(1.0, t * 1.15)) ** 1.2
            line.append(direction)
        directions.append(line)
    for _ in range(10):  # even out the skull's bumps, keep the overall fit
        radii = (2 * radii + numpy.roll(radii, 1, 1) + numpy.roll(radii, -1, 1)) / 4
        radii[1:-1] = (2 * radii[1:-1] + radii[:-2] + radii[2:]) / 4
    radii[-1] = radii[-1].mean()
    grid = [[centre + directions[r][c] * float(radii[r, c]) for c in range(CROWN_COLUMNS)] for r in range(CROWN_ROWS + 1)]
    if style.get('flat_top'):
        limit = max(p.z for p in grid[-1]) - style['flat_top']
        for line in grid:
            for p in line:
                if p.z > limit - 0.012:
                    p.z = limit - 0.012 + 0.012 * (1 - math.exp(-(p.z - limit + 0.012) / 0.012))
    return grid


def crown_mesh(grid, seams):
    """Vertices, faces and cylindrical UVs; `seams` panels get a shallow groove at their borders."""
    vertices, uvs, faces = [], [], []
    columns = CROWN_COLUMNS + 1
    for r, line in enumerate(grid):
        for c in range(columns):
            vertices.append(line[c % CROWN_COLUMNS].copy())
            uvs.append((c / CROWN_COLUMNS, 0.98 * r / CROWN_ROWS + 0.01))
    for r in range(CROWN_ROWS):
        for c in range(CROWN_COLUMNS):
            a = r * columns + c
            faces.append((a, a + columns, a + columns + 1, a + 1))
    return vertices, faces, uvs


def weave(height, width, colour, scale, seed):
    noise = numpy.random.default_rng(seed)
    y, x = numpy.mgrid[0:height, 0:width]
    twill = 0.5 + 0.5 * numpy.sin((x + y) * 2 * math.pi / scale)
    coarse = noise.normal(size=(height // 16 + 2, width // 16 + 2))
    rows, cols = numpy.arange(height) / 16, numpy.arange(width) / 16
    r0, c0 = rows.astype(int), cols.astype(int)
    fr, fc = (rows - r0)[:, None], (cols - c0)[None, :]
    blotch = (coarse[r0][:, c0] * (1 - fr) + coarse[r0 + 1][:, c0] * fr) * (1 - fc) + (coarse[r0][:, c0 + 1] * (1 - fr) + coarse[r0 + 1][:, c0 + 1] * fr) * fc
    shade = 1 + 0.10 * (twill - 0.5) + 0.03 * blotch + 0.03 * noise.normal(size=(height, width))
    return srgb(colour)[None, None, :] * shade[..., None]


def emblem(rgb, centre, size, thread, ground):
    """An embroidered roundel with a high-wing model seen from above (original artwork, drawn here)."""
    height, width, _ = rgb.shape
    y, x = numpy.mgrid[0:height, 0:width].astype(numpy.float64)
    x, y = (x - centre[0]) / size[0], (y - centre[1]) / size[1]
    r = numpy.hypot(x, y)
    def box(cx, cy, w, h, bevel):
        return numpy.maximum(numpy.abs(x - cx) - w, numpy.abs(y - cy) - h) - bevel
    plane = numpy.minimum.reduce([box(0, 0.02, 0.05, 0.50, 0.04), box(0, -0.14, 0.62, 0.075, 0.05), box(0, 0.47, 0.22, 0.045, 0.04), box(0, -0.52, 0.17, 0.0, 0.025)])
    stitch = 1 + 0.12 * numpy.sin(numpy.arange(width)[None, :] * 1.7)
    for mask, colour in ((r < 1.0, thread), (r < 0.89, ground), ((plane < 0) & (r < 0.89), thread)):
        rgb[mask] = (srgb(colour)[None, None, :] * stitch[..., None] * numpy.ones_like(rgb))[mask]


def separate_lining(obj, outside):
    """Solidify copies the UVs to the inner face. One whole tile aside it samples the same cloth, but the bake gives
    it an island of its own; otherwise the dark lining is baked over the outside."""
    uv = obj.data.uv_layers.active.data
    for polygon in obj.data.polygons[outside:]:
        for loop in polygon.loop_indices:
            uv[loop].uv.x += 2.0


def build_cap(spec):
    style = {'rim': (0.033, 0.024), 'lift': 0.010, 'front': 0.016}
    grid = build_crown(style)
    vertices, faces, uvs = crown_mesh(grid, 6)
    height, width = 512, 1024
    cloth = weave(height, width, spec['colour'], 4.0, 7)
    x = numpy.arange(width) / width
    for seam in range(6):
        offset = numpy.abs((x - (seam / 6)) % 1.0)
        offset = numpy.minimum(offset, 1 - offset) * width
        cloth[:, offset < 2] *= 0.62
        stitched = (numpy.abs(offset - 7) < 1.2)[None, :] & ((numpy.arange(height) % 9) < 6)[:, None]
        cloth[stitched] = cloth[stitched] * 0.4 + srgb(spec['thread']) * 0.6
    cloth[-34:-31] *= 0.7  # rim seam
    # The front of the cap is the texture's wrap-around seam, so the emblem is drawn on a rolled copy.
    rolled = numpy.roll(cloth, width // 2, axis=1)
    emblem(rolled, (width / 2, height * 0.66), (60, 80), spec.get('emblem', spec['thread']), spec['badge'])
    cloth = numpy.roll(rolled, -(width // 2), axis=1)
    crown = new_object('Headgear_crown', vertices, faces, material('Pilot.cloth.cap', (1, 1, 1), 0.88, image_from('cap_crown', cloth)), uvs)
    # Bill: from the front 124 degrees of the rim, curved across and dipping forward.
    across, deep = 28, 8
    points, bill_uvs, bill_faces = [], [], []
    for i in range(across + 1):
        u = 2 * i / across - 1
        column = (u * 62 / 360 * CROWN_COLUMNS) % CROWN_COLUMNS
        c0 = int(column)
        base = grid[0][c0 % CROWN_COLUMNS].lerp(grid[0][(c0 + 1) % CROWN_COLUMNS], column - c0)
        reach = spec.get('bill', 0.070) * (1 - abs(u) ** 2.6) ** 0.55
        for j in range(deep + 1):
            v = j / deep
            forward = reach * v
            points.append(Vector((base.x * (1 + 0.04 * v), base.y - 0.002 + forward, base.z + 0.001 - 0.20 * forward - 1.2 * forward ** 2 - 0.016 * u * u * v)))
            bill_uvs.append((0.02 + 0.96 * i / across, 0.02 + 0.96 * v))
    for i in range(across):
        for j in range(deep):
            a = i * (deep + 1) + j
            bill_faces.append((a, a + deep + 1, a + deep + 2, a + 1))
    fabric = weave(256, 512, spec.get('bill_colour', spec['colour']), 4.0, 11)
    for row in range(24, 236, 26):  # stitched rows along the bill
        dash = (numpy.arange(512) % 9) < 6
        fabric[row:row + 2, dash] = fabric[row:row + 2, dash] * 0.45 + srgb(spec['thread']) * 0.55
    bill = new_object('Headgear_bill', points, bill_faces, material('Pilot.cloth.bill', (1, 1, 1), 0.88, image_from('cap_bill', fabric)), bill_uvs)
    for obj, thickness in ((crown, 0.0015), (bill, 0.0028)):
        solid = obj.modifiers.new('solid', 'SOLIDIFY')
        solid.thickness, solid.offset = thickness, -1.0 if obj is crown else 0.0
        outside = len(obj.data.polygons)
        apply_modifiers(obj)
        separate_lining(obj, outside)
    top = grid[-1][0]
    bpy.ops.mesh.primitive_uv_sphere_add(segments=12, ring_count=6, radius=0.0075, location=(top.x, top.y, top.z))
    button = bpy.context.object
    button.name = 'Headgear_button'
    button.scale.z = 0.5
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    button.data.materials.append(material('Pilot.cloth.button', tuple(linear(spec['colour'])), 0.9))
    button.data.polygons.foreach_set('use_smooth', [True] * len(button.data.polygons))
    return grid


def build_field_hat(spec):
    """A soft wide-brim field hat: flattened crown, cloth band and a slightly wavy all-round brim."""
    style = {'rim': (0.036, 0.016), 'lift': 0.016, 'front': 0.006, 'flat_top': 0.014}
    grid = build_crown(style)
    vertices, faces, uvs = crown_mesh(grid, 4)
    cloth = weave(512, 1024, spec['colour'], 5.0, 3)
    cloth[-150:-60] = weave(90, 1024, spec['band'], 5.0, 5)  # band above the brim
    cloth[-152:-149] *= 0.6
    cloth[-61:-58] *= 0.6
    crown = new_object('Headgear_crown', vertices, faces, material('Pilot.cloth.hat', (1, 1, 1), 0.92, image_from('hat_crown', cloth)), uvs)
    rings, points, brim_uvs, brim_faces = 7, [], [], []
    for c in range(CROWN_COLUMNS + 1):
        base = grid[0][c % CROWN_COLUMNS]
        phi = 2 * math.pi * c / CROWN_COLUMNS
        out = Vector((math.sin(phi), math.cos(phi), 0.0))
        for j in range(rings + 1):
            v = j / rings
            reach = spec.get('brim', 0.062) * v
            wave = 0.004 * math.sin(3 * phi + 0.7) + 0.003 * math.sin(5 * phi + 2.0)
            roll_up = 0.010 * abs(math.sin(phi)) ** 3  # sides lift a little, front and back dip
            points.append(base + out * reach + Vector((0, 0, 0.001 - 0.26 * reach + (wave + roll_up) * v * v)))
            brim_uvs.append((c / CROWN_COLUMNS, 0.02 + 0.96 * v))
    for c in range(CROWN_COLUMNS):
        for j in range(rings):
            a = c * (rings + 1) + j
            brim_faces.append((a, a + rings + 1, a + rings + 2, a + 1))
    fabric = weave(192, 1024, spec['colour'], 5.0, 9)
    for row in range(10, 180, 24):
        fabric[row:row + 2] *= 0.72
    brim = new_object('Headgear_brim', points, brim_faces, material('Pilot.cloth.brim', (1, 1, 1), 0.92, image_from('hat_brim', fabric)), brim_uvs)
    for obj, thickness in ((crown, 0.0015), (brim, 0.0025)):
        solid = obj.modifiers.new('solid', 'SOLIDIFY')
        solid.thickness, solid.offset = thickness, -1.0 if obj is crown else 0.0
        outside = len(obj.data.polygons)
        apply_modifiers(obj)
        separate_lining(obj, outside)
    return grid


def fit_hair_under(grid):
    """Hair above the rim is hidden by the hat: delete it well inside, press the rest against the skull."""
    centre = Vector((EYE_X, sum(p.y for p in grid[0]) / CROWN_COLUMNS, EYE_Z + 0.035))
    for hair in parts('short0', 'ponytail'):
        mesh = bmesh.new()
        mesh.from_mesh(hair.data)
        doomed = []
        for vertex in mesh.verts:
            flat = Vector((vertex.co.x - centre.x, vertex.co.y - centre.y, 0.0))
            phi = math.atan2(flat.x, flat.y) % (2 * math.pi)
            rim = grid[0][int(round(phi / (2 * math.pi) * CROWN_COLUMNS)) % CROWN_COLUMNS]
            limit = Vector((rim.x - centre.x, rim.y - centre.y, 0.0)).length
            above = vertex.co.z - rim.z
            if above > 0.012 and flat.length < limit + 0.05:
                doomed.append(vertex)
            elif above > -0.045 and flat.length > limit - 0.003 and flat.length < limit + 0.05:
                # Near the rim the hair must sit inside the band, easing back to its own volume below.
                blend = float(smoothstep(-0.045, -0.004, above))
                target = flat.normalized() * (limit - 0.003)
                vertex.co.x += (centre.x + target.x - vertex.co.x) * blend
                vertex.co.y += (centre.y + target.y - vertex.co.y) * blend
        bmesh.ops.delete(mesh, geom=doomed, context='VERTS')
        mesh.to_mesh(hair.data)
        mesh.free()


# --- Sunglasses --------------------------------------------------------------------------------------------------
def tube(name, path, radius_x, radius_z, mat, closed=False, sides=6):
    vertices, faces, count = [], [], len(path)
    for i, p in enumerate(path):
        ahead = path[(i + 1) % count] if closed or i + 1 < count else p
        behind = path[i - 1] if closed or i > 0 else p
        tangent = (ahead - behind).normalized()
        side = tangent.cross(Vector((0, 1, 0)) if abs(tangent.y) < 0.9 else Vector((0, 0, 1))).normalized()
        up = side.cross(tangent).normalized()
        for k in range(sides):
            a = 2 * math.pi * k / sides
            vertices.append(p + side * math.cos(a) * radius_x + up * math.sin(a) * radius_z)
    for i in range(count if closed else count - 1):
        for k in range(sides):
            a, b = i * sides, ((i + 1) % count) * sides
            faces.append((a + k, a + (k + 1) % sides, b + (k + 1) % sides, b + k))
    return new_object(name, vertices, faces, mat)


def build_sunglasses(spec):
    """Wrap-around frames on this face: the lens plane clears the brows and cheeks, the arms rest on the ears."""
    frame = material('Pilot.gloss.frame', tuple(linear(spec['frame'])), 0.35)
    lens = material('Pilot.gloss.lens', tuple(linear(spec['lens'])), 0.08)
    half_w, half_h = spec.get('width', 0.029), spec.get('height', 0.0205)
    centre_z = EYE_Z - 0.002
    def outline(steps):
        for i in range(steps):
            a = 2 * math.pi * i / steps
            c, s = math.cos(a), math.sin(a)
            n = 2.7  # superellipse: rounded rectangle
            x, z = half_w * math.copysign(abs(c) ** (2 / n), c), half_h * math.copysign(abs(s) ** (2 / n), s)
            yield x, z * (1.0 - 0.10 * (x / half_w)) - 0.0015 * (x / half_w)
    wrap = 3.2
    def lens_y(x):
        return -wrap * max(0.0, abs(x) - 0.010) ** 2
    # Clearance: push the glasses forward until every lens point is 3 mm in front of the skin.
    front = EYE_FRONT + 0.006
    for sign in (-1, 1):
        for x, z in outline(24):
            px = EYE_X + sign * (EYE_HALF + x)
            hit = BODY_TREE.ray_cast(Vector((px, EYE_FRONT + 0.12, centre_z + z)), Vector((0, -1, 0)), 0.2)
            if hit[0] is not None:
                front = max(front, hit[0].y + 0.003 - lens_y(EYE_HALF + x))
    front = min(front, EYE_FRONT + 0.020)
    ear = coords(BODY)
    ear = ear[(numpy.abs(ear[:, 2] - EYE_Z) < 0.035)]
    for sign in (-1, 1):
        side = 'L' if sign < 0 else 'R'
        rim = [Vector((EYE_X + sign * (EYE_HALF + x), front + lens_y(EYE_HALF + x), centre_z + z)) for x, z in outline(28)]
        tube('Glasses_rim_' + side, rim, 0.0021, 0.0026, frame, closed=True)
        hub = sum(rim, Vector()) / len(rim) + Vector((0, 0.0022, 0))
        mid = [p.lerp(hub, 0.5) + Vector((0, 0.0014, 0)) for p in rim]
        n = len(rim)
        faces = [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)] + [(n + i, n + (i + 1) % n, 2 * n) for i in range(n)]
        new_object('Glasses_lens_' + side, rim + mid + [hub], faces, lens)
        on_side = ear[(ear[:, 0] - EYE_X) * sign > 0.055]
        outer = on_side[numpy.abs(on_side[:, 0] - EYE_X).argmax()]  # the ear's outermost point
        hinge = max(rim, key=lambda p: (p.x - EYE_X) * sign) + Vector((0, 0, 0.007))
        root = Vector((float(outer[0]) - sign * 0.010, float(outer[1]) + 0.008, EYE_Z + 0.012))
        path = [hinge, hinge.lerp(root, 0.12) + Vector((sign * 0.003, 0, 0)), hinge.lerp(root, 0.5) + Vector((sign * 0.003, 0, 0)), root,
                root + Vector((0, -0.018, -0.006)), root + Vector((-sign * 0.002, -0.030, -0.024))]
        # The arm must stay outside the temple.
        for i, p in enumerate(path[1:-1], 1):
            hit = BODY_TREE.ray_cast(Vector((EYE_X, p.y, p.z)), Vector((sign, 0, 0)), 0.12)
            if hit[0] is not None and (hit[0].x + sign * 0.002 - p.x) * sign > 0:
                p.x = hit[0].x + sign * 0.002
        tube('Glasses_arm_' + side, path, 0.0014, 0.0030, frame)
    bridge = [Vector((EYE_X + x, front + 0.0015 - 2.0 * x * x, centre_z + 0.006 + 0.002 * math.cos(x / 0.006))) for x in numpy.linspace(-(EYE_HALF - half_w) - 0.001, EYE_HALF - half_w + 0.001, 5)]
    tube('Glasses_bridge', bridge, 0.0020, 0.0026, frame)
    print('SUNGLASSES=' + json.dumps({'front_mm_ahead_of_eye': round((front - EYE_FRONT) * 1000, 1)}))


# --- Assemble ----------------------------------------------------------------------------------------------------
for obj in list(SCENE.objects):
    if obj.type != 'MESH':
        bpy.data.objects.remove(obj, do_unlink=True)
if 'split_suit' in SPEC:
    split_suit(one('casualsuit'), SPEC['split_suit'])
    GARMENTS = [o for o in SCENE.objects if o.type == 'MESH' and any(w in o.name.lower() for w in ('shirt', 'pants', 'suit', 'polo'))]
if 'smile_m' in SPEC:
    soften_face(SPEC['smile_m'])
    BODY_TREE = tree_of(BODY)
if 'trim_beard_m' in SPEC:
    for beard in parts('beard', 'moustache'):
        trim_beard(beard, SPEC['trim_beard_m'])
if SPEC.get('drape'):
    activate(FORM)
    FORM.modifiers.new('collide', 'COLLISION')
    FORM.collision.thickness_outer = 0.002
    FORM.collision.cloth_friction = 12.0
    for word, settings in SPEC['drape'].items():
        garment = one(word)
        drape(garment, settings)
        print('PUSHED_OUT=%s:%d' % (garment.name, push_out(garment, FORM_TREE, 0.002)))
    FORM.modifiers.clear()
if 'untucked' in SPEC:
    shirt, trousers = one(SPEC['untucked'][0]), one(SPEC['untucked'][1])
    print('OVER_TROUSERS=%d' % push_out(shirt, tree_of(trousers), 0.006))
    if not SEATED:
        hang_over(shirt, trousers, 0.007)
bpy.data.objects.remove(FORM, do_unlink=True)
for word, settings in SPEC.get('drape', {}).items():
    # The simulation needs a finer mesh than the High model may keep.
    garment = one(word)
    garment.data.calc_loop_triangles()
    ratio = settings['triangles'] / len(garment.data.loop_triangles)
    if ratio < 1.0:
        reduce = garment.modifiers.new('reduce', 'DECIMATE')
        reduce.ratio = ratio
        apply_modifiers(garment)
if parts('strap'):
    rebuild_strap()
remove_hidden_skin()
for word, colour in SPEC.get('dye', {}).items():
    for obj in parts(word):
        dye(obj, colour)
for word, colour in SPEC.get('reweave', {}).items():
    reweave(one(word), colour)
tan_skin(1.0, SPEC.get('skin_tone', (1.0, 1.0, 1.0)))
if 'brow_lift_m' in SPEC:
    # Raise and level the brows: MakeHuman's low inner ends read as a frown.
    brow = one('eyebrow')
    p = coords(brow)
    inner = 1 - smoothstep(0.012, 0.050, numpy.abs(p[:, 0] - EYE_X))
    p[:, 2] += SPEC['brow_lift_m'] * (0.45 + 0.55 * inner)
    for i, q in enumerate(p):  # stay on the skin
        location, normal, _, _ = BODY_TREE.find_nearest(Vector(q))
        p[i] = location + normal * 0.0012
    set_coords(brow, p)
LEVEL = turn_everything(Quaternion(SCENE['head_turn']).inverted()) if 'head_turn' in SCENE else None
if 'cap' in SPEC:
    fit_hair_under(build_cap(SPEC['cap']))
elif 'field_hat' in SPEC:
    fit_hair_under(build_field_hat(SPEC['field_hat']))
if 'sunglasses' in SPEC:
    build_sunglasses(SPEC['sunglasses'])
if LEVEL is not None:
    turn_everything(LEVEL)
for obj in SCENE.objects:
    obj.data.polygons.foreach_set('use_smooth', [True] * len(obj.data.polygons))
print('SHAPED_TRIANGLES=' + json.dumps({o.name: sum(len(p.vertices) - 2 for p in o.data.polygons) for o in SCENE.objects}, sort_keys=True))
bpy.ops.wm.save_as_mainfile(filepath=str(OUTPUT))
