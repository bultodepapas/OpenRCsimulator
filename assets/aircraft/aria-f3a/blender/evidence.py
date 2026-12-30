"""Additional close-ups of the revised fittings on the reopened Aria master."""
import sys
from pathlib import Path

import bpy

sys.dont_write_bytecode = True
sys.path.insert(0,str(Path(__file__).resolve().parent))
import build


def detail(view, direction, target, width, layers, omit=()):
    if '--' in sys.argv and view not in sys.argv[sys.argv.index('--')+1:]:
        return
    build.VIEWS[view] = (direction,target,width,())
    build.frame(view)
    for ob in scene.objects:
        if ob.type in ('MESH','FONT'):
            ob.hide_render = (not ob.users_collection[0].name.startswith(layers)
                              or ob.name.startswith(omit))
    scene.render.filepath = str(Path(bpy.data.filepath).with_name(view+'.jpg'))
    bpy.ops.render.render(write_still=True)


scene = bpy.context.scene
scene.render.resolution_x,scene.render.resolution_y = 1920,1080
scene.render.image_settings.file_format = 'JPEG'
scene.render.image_settings.quality = 97
scene.cycles.samples = 8
# The following poses are temporary, and only exist in this background job.
release = [ob for ob in scene.objects if ob.users_collection[0].name.startswith('16')]
for ob in release:
    ob.location.x += -.016 if ob.location.x<0 else .016
detail('tongue',(-2.4,-1.95,1.2),(-65,338,137),91,('02','16'),('Petrol blue','Canopy reveal','Hatch return'))
for ob in release:
    ob.location.x += .016 if ob.location.x<0 else -.016
detail('foot',(-3,-.92,.26),(-612,770,-94),164,('07','18'),('Strut hard point','lower • core rib','Rib spine','Rib cap'))
detail('seat',(-1.6,-2.21,1.27),(0,525,-139),285,('05','50'),
       ('Longitudinal','Sled tenon','Rail keeper','Root','Joiner','Floating'))
bpy.data.objects['lower_aileron_left_hinge'].rotation_euler.x = .36
bpy.context.view_layer.update()
detail('knuckle',(-.94,1.3,-2.24),(-585.12,825.43,-107),55,('07','17'))
