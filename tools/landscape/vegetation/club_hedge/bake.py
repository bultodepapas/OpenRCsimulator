"""Render front, back and overhead albedo for four 8 m lengths of imported shrubs."""
import math
import random
import sys
from pathlib import Path

import bpy
from mathutils import Matrix, Vector

here = Path(__file__).resolve().parent
sys.path.insert(0, str(here.parent))
from bake_hedge_impostor import _route_material_to_unlit_albedo

source, work = [Path(p).resolve() for p in sys.argv[sys.argv.index('--') + 1:]]
foliage = source / 'landscapelab/Natural/Plants/Foliage'
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.render.engine = 'CYCLES'
scene.cycles.samples = 3
scene.cycles.device = 'CPU'
scene.cycles.transparent_max_bounces = 32
scene.render.film_transparent = True
scene.render.resolution_percentage = 100
scene.render.resolution_x = 512
scene.render.resolution_y = 192
scene.render.image_settings.color_mode = 'RGBA'
scene.view_settings.view_transform = 'Standard'
scene.render.threads_mode = 'FIXED'
scene.render.threads = 4
bpy.ops.import_scene.gltf(filepath=str(work / 'hazel.gltf'))
hazel = [o for o in bpy.context.selected_objects if o.type == 'MESH']
for mat in bpy.data.materials:
    _route_material_to_unlit_albedo(mat, .5, 'MASK')


def templates(objects):
    """Retain each source component's world transform, then fit the whole plant."""
    points = [o.matrix_world @ Vector(p) for o in objects for p in o.bound_box]
    bounds = [(min(p[i] for p in points), max(p[i] for p in points)) for i in range(3)]
    center = Vector(((bounds[0][0] + bounds[0][1])/2, (bounds[1][0] + bounds[1][1])/2, bounds[2][0]))
    result = [(o.data, Matrix.Translation(-center) @ o.matrix_world, bounds[2][1]-bounds[2][0]) for o in objects]
    for o in objects:
        o.hide_render = True
    return result


forms = {'hazel': templates(hazel)}
for name, mesh, texture in [('holly', 'group', 'ilex-twig-01'), ('prunus', 'medium', 'prunus-twig-01')]:
    bpy.ops.wm.obj_import(filepath=str(foliage / f'Meshes/Shrub/{mesh}.obj'), forward_axis='NEGATIVE_Z', up_axis='Y')
    plants = list(bpy.context.selected_objects)
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    tex = nodes.new('ShaderNodeTexImage')
    tex.image = bpy.data.images.load(str(foliage / f'Textures/{texture}.png'))
    bsdf = nodes.get('Principled BSDF')
    mat.node_tree.links.new(tex.outputs['Color'], bsdf.inputs['Base Color'])
    mat.node_tree.links.new(tex.outputs['Alpha'], bsdf.inputs['Alpha'])
    _route_material_to_unlit_albedo(mat, .4, 'MASK')
    for o in plants:
        o.data.materials.clear()
        o.data.materials.append(mat)
    forms[name] = templates(plants)

# Ground the clumps with short turf tufts along their shoulders. The existing
# club grass is source geometry with its original alpha-cutout photograph.
grass_file = here.parents[3] / 'app/assets/landscape/vegetation/models/lolipop_grass_2026/grass_lolipop_tall.gltf'
bpy.ops.import_scene.gltf(filepath=str(grass_file))
grass = [o for o in bpy.context.selected_objects if o.type == 'MESH']
for o in grass:
    for mat in o.data.materials:
        _route_material_to_unlit_albedo(mat, .5, 'MASK')
forms['grass'] = templates(grass)

bpy.ops.object.camera_add()
cam = bpy.context.object
cam.data.type = 'ORTHO'
cam.data.ortho_scale = 8
scene.camera = cam
for variant in range(4):
    rng = random.Random(30611 + variant)
    instances = []
    for name, count, low, high, offset in [('hazel', 5, 1.65, 2.08, .12), ('holly', 9, 1.05, 1.65, -.23),
                                             ('prunus', 5, 1.1, 1.85, .19), ('grass', 31, .19, .54, -.91),
                                             ('grass', 23, .15, .46, .88), ('holly', 8, .42, .95, -.67)]:
        for i in range(count):
            x = -4 + (8*i)/(count-1) + rng.uniform(-.45, .45)
            y = offset + rng.uniform(-.36, .36)
            h = rng.uniform(low, high)
            root_z = rng.uniform(-.17, -.06) if name == 'hazel' else -.03
            rotation = Matrix.Rotation(rng.uniform(0, math.tau), 4, 'Z')
            for mesh, transform, original_height in forms[name]:
                o = bpy.data.objects.new(name, mesh)
                scene.collection.objects.link(o)
                o.matrix_world = Matrix.Translation((x,y,root_z)) @ rotation @ Matrix.Scale(h/original_height,4) @ transform
                instances.append(o)
    for side, eye, target in [('front',(0,-12,1.48),(0,0,1.48)), ('back',(0,12,1.48),(0,0,1.48)),
                              ('top',(0,0,12),(0,0,0))]:
        cam.location = eye
        cam.rotation_euler = (Vector(target)-Vector(eye)).to_track_quat('-Z','Y').to_euler()
        scene.render.filepath = str(work/f'{variant}-{side}.png')
        bpy.ops.render.render(write_still=True)
    for o in instances:
        bpy.data.objects.remove(o, do_unlink=True)
