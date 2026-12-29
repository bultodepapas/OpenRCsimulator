"""Illustrate an unlatched upper root. Run on the C master without saving."""
import sys
from pathlib import Path
import bpy
from mathutils import Vector
sys.dont_write_bytecode = True
sys.path.insert(0,str(Path(__file__).resolve().parent))
import build

scene = bpy.context.scene
build.VIEWS['register'] = ((1.12,-1.90,1.35),(145,553,164),615,())
build.frame('register')
targets = {}
for ob in scene.objects:
    if ob.type not in ('MESH','FONT'):
        continue
    x,y,z = ob.matrix_world.translation
    kind = ob.users_collection[0].name[:2]
    keep = False
    shift = 0
    if kind=='06' or (kind=='17' and z>.13 and not ob.name.startswith('Root lock')):
        keep = True
        if x>0 and not ob.name.startswith('Root key'):
            shift = .124
    if kind=='05' and ob.name.startswith(('Root socket','Floating joiner','Joiner bearing','Root reinforcement','Register bush','Key seat','F01 ')):
        keep = z>.14 or ob.name.startswith('F01 ')
    if kind=='44' and ob.name.startswith('Upper aileron'):
        keep = True
    if kind=='19' and ob.name.startswith(('Panel connector','Connector key','PWM lead')) and z>.13:
        keep = True
        if x>0:
            shift = .124
    ob.hide_render = not keep
    if shift:
        targets[ob] = ob.matrix_world.copy()
for ob,rest in targets.items():
    mat = rest.copy()
    mat.translation += Vector((.124,0,0))
    ob.matrix_world = mat
bpy.context.view_layer.update()
scene.render.resolution_x,scene.render.resolution_y = 1920,1080
scene.render.image_settings.file_format = 'JPEG'
scene.render.image_settings.quality = 97
scene.cycles.samples = 8
scene.render.filepath = str(Path(bpy.data.filepath).with_name('register.jpg'))
bpy.ops.render.render(write_still=True)
for ob,rest in targets.items():
    ob.matrix_world = rest
bpy.context.view_layer.update()
assert max((ob.matrix_world.translation-rest.translation).length for ob,rest in targets.items())<.000001
print('Fitting illustration, restored matrices',len(targets))
