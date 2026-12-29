"""Generate and reopen the Aria master, then audit or photograph it."""
import argparse
from pathlib import Path
import sys

import bpy
from mathutils import Vector

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import studio
from studio import xyz

# Coordinates are in the design frame. An orthographic width of zero fits the
# projected vertices with a small margin. Explicit widths are for detail shots.
VIEWS = {
    'portrait': ((-2.63,-2.12,1.45), (0,910,-25), 0, ()),
    'open': ((-2.63,-2.12,1.45), (0,910,-25), 0, ('01','02','03','04','10','11','12','13','14','15','16')),
    'nose': ((-1.67,-3,1.03), (0,169,0), 970, ()),
    'wing': ((-1.3,.3,-3.4), (-406,704,-107), 446, ('01','02','03','04','10','11','12','13','14','15','16')),
    'service': ((-.35,-.08,3), (0,690,80), 1020, ()),
    'exchange': ((-1.7,-1.2,1.08), (0,614,205), 1075, ()),
    'deflection': ((2.5,1.8,.6), (0,1725,53), 1090, ()),
    'servobay': ((-.6,.47,-2.8), (-382,739,-107), 160, ()),
    'sockets': ((-1.47,-.8,1.12), (0,573,124), 694, ('01','02','03','04','10','11','12','13','14','15','16')),
    'profile': ((-4,0,.04), (0,980,0), 0, ()),
    'plan': ((0,0,4), (0,930,0), 0, ()),
    'belly': ((-.6,1.1,-3.2), (0,930,0), 0, ()),
    'rear': ((2.6,2.3,.98), (0,1000,0), 0, ()),
    'front': ((0,-4,.04), (0,920,-30), 0, ()),
    'right': ((4,0,.02), (0,960,0), 0, ()),
    'aft': ((0,4,0), (0,920,0), 0, ()),
    'transmission': ((-2.8,-1.56,-1.68),(0,161,-9),259,('01','02','03','04','05','06','07','08','10','11','12','13','14','15','16','17','30','31','50')),
    'airframe': ((-2.2,-1.62,1.42), (0,940,0), 0, ('01','02','03','04','10','11','12','13','14','15','16')),
    'installation': ((-2.5,-1.26,1.6), (0,590,0), 1180, ('01','02','03','04','06','07','08','10','11','12','13','14','15','16','17','18','19')),
    'radio': ((.03,0,3), (0,664,0), 810, ('01','02','03','04','06','07','08','10','11','12','13','14','15','16','17','18','19')),
    'drive': ((-2.7,-1.29,1.28), (0,191,0), 436, ('01','02','03','04','06','07','08','10','11','12','13','14','15','16')),
    'gear': ((-3,-1.85,.65), (-282,467,-263), 510, ()),
    'servo': ((-1.6,1,-3), (-405,798,-114), 280, ()),
    'tail': ((-3,1.8,.7), (0,1700,65), 1130, ()),
}


def look(cam, position, target):
    cam.location = position
    cam.rotation_euler = (target-position).to_track_quat('-Z','Y').to_euler()


def setup():
    sc = bpy.context.scene
    sc.world = bpy.data.worlds.new('Softbox')
    bg = sc.world.node_tree.nodes.get('Background')
    bg.inputs[0].default_value = (.45,.52,.66,1)
    bg.inputs[1].default_value = .40
    sc.render.engine = 'CYCLES'
    sc.cycles.samples = 48
    sc.cycles.use_denoising = True
    sc.cycles.max_bounces = 6
    sc.render.resolution_x,sc.render.resolution_y = 2560,1440
    sc.render.resolution_percentage = 100
    sc.view_settings.view_transform = 'AgX'
    sc.view_settings.look = 'AgX - Medium High Contrast'
    sc.render.image_settings.file_format = 'PNG'
    sc.render.film_transparent = False
    collection = bpy.data.collections.new("90  ·  Studio")
    sc.collection.children.link(collection)
    def add(name, data):
        obj = bpy.data.objects.new(name,data)
        collection.objects.link(obj)
        return obj
    for name,pos,power,w,h,col in [
        ('Key',(-1.5,.4,2.6),124,2.45,1.2,(1,.93,.84)),
        ('Roof',(.3,-1.5,3.2),85,3.5,.53,(.91,.96,1)),
        ('Rim',(.48,-2.9,1.8),107,2.3,.56,(.84,.90,1)),
        ('Card',(-2.15,-2.75,.42),63,1.75,.27,(.96,.96,1)),
        ('Nose',(.7,1.35,.1),49,1.28,.29,(1,.88,.78)),
        ('Fill',(.9,-.65,-2.25),72,2,1,(.8,.89,1))]:
        light = bpy.data.lights.new(name,'AREA')
        light.shape = 'RECTANGLE'
        light.size,light.size_y = w,h
        light.energy,light.color = power,col
        look(add(name,light), Vector(pos), Vector((0,-.86,0)))
    # The floor follows the tangent shared by main tyres and the tailwheel.
    data = bpy.data.meshes.new('Cyclorama')
    data.from_pydata([(x,y,-.397494-.173769*(y+.45)) for x,y in [(-30,-30),(30,-30),(30,30),(-30,30)]],[],[(0,1,2,3)])
    data.materials.append(studio.paint('Chalk','8795a5',.05,.53,.02))
    add('Floor',data)
    sc.camera = add('Portrait',bpy.data.cameras.new('Aria camera'))
    sc.camera.data.type = 'ORTHO'
    sc.camera.data.clip_start = .005
    sc.camera.data.clip_end = 45
    bpy.context.view_layer.update()
    frame('portrait')
    # Open in a clean, zoomable solid view with paint colours and no rig clutter.
    for screen in bpy.data.screens:
        for area in screen.areas:
            if area.type != 'VIEW_3D':
                continue
            space = area.spaces.active
            space.shading.color_type = 'MATERIAL'
            space.shading.show_cavity = True
            space.shading.cavity_type = 'WORLD'
            space.overlay.show_overlays = False
            space.clip_start = .001
            space.region_3d.view_rotation = sc.camera.rotation_euler.to_quaternion()
            space.region_3d.view_location = (0,-.88,0)
            space.region_3d.view_distance = 2.03
            space.region_3d.view_perspective = 'ORTHO'
    # Second and third view layers are inspection presets. F12 only needs
    # the complete model, so the two inspection layers do not double-render.
    sc.view_layers[0].name = '01   Complete'
    for name,omit in [('02   Airframe',VIEWS['airframe'][3]),
                      ('03   Power and radio',VIEWS['radio'][3]+('05','09','50','52')),
                      ('04   Exterior',('05','06','07','08','32','33','34','40','41','42','43','44','46'))]:
        layer = sc.view_layers.new(name)
        layer.use = False
        for item in layer.layer_collection.children:
            item.exclude = item.name.startswith(omit)
    for layer in sc.view_layers:
        layer.layer_collection.children[collection.name].hide_viewport = True
    info = bpy.data.texts.new('START HERE')
    info.write("ARIA  /  27     •     F3A     •     10S     •     COAXIAL\n\n"
               "Use the View Layer menu at upper right to switch between Complete, Airframe, Power and radio, and Exterior.\n"
               "Select the named hinge empties in the Outliner. Local X for wing hinges, Z for rudder. Servo cranks and links follow for inspection.\n"
               "Rotate propeller around Y. The second rotor and motor follow.\nRemove the transverse screws in 16 before lifting canopy_hatch on Z. Hide the restraints in 46. Set unplug_mm on each pack to 8 before lifting it on Z.\n"
               "Dimensions in mm. This original visual model is not a flight or manufacturing specification.\n")


def frame(name):
    import numpy as np
    sc = bpy.context.scene
    direction, target, width, hidden = VIEWS[name]
    target = xyz(target)
    cam = sc.camera
    look(cam,target+xyz(direction).normalized()*5,target)
    for col in bpy.data.collections:
        col.hide_render = col.name.startswith(hidden)
    bpy.data.objects['Floor'].hide_render = name not in ('portrait','gear','rear','open')
    if name == 'open':
        frame('portrait')
        for col in bpy.data.collections:
            col.hide_render = col.name.startswith(hidden)
        return
    if not width:
        # Fit vertex projections, including the individual propeller blades.
        basis = np.array(cam.rotation_euler.to_matrix())[:,:2]
        low, high = np.ones(2)*100, np.ones(2)*-100
        for obj in sc.objects:
            if obj.type != 'MESH' or obj.name=='Floor' or obj.users_collection[0].hide_render:
                continue
            v = np.empty(len(obj.data.vertices)*3,dtype=np.float32)
            obj.data.vertices.foreach_get('co',v)
            matrix = np.array(obj.matrix_world)
            points = v.reshape(-1,3) @ (matrix[:3,:3].T @ basis) + (matrix[:3,3]-target[:]) @ basis
            low = np.minimum(low,points.min(axis=0))
            high = np.maximum(high,points.max(axis=0))
        cam.location += Vector(basis @ ((low+high)*.5))
        w,h = high-low
        width = max(w,h*sc.render.resolution_x/sc.render.resolution_y)*1120
    cam.data.ortho_scale = width*.001


def render(args):
    sc = bpy.context.scene
    sc.render.resolution_x = args.width
    sc.render.resolution_y = int(args.width*9/16)
    sc.cycles.samples = args.samples
    sc.render.image_settings.file_format = 'JPEG'
    sc.render.image_settings.quality = 97
    if args.gpu:
        prefs = bpy.context.preferences.addons['cycles'].preferences
        prefs.compute_device_type = args.gpu
        prefs.refresh_devices()
        for d in prefs.devices:
            d.use = d.type == args.gpu
        assert any(d.use for d in prefs.devices), 'No requested Cycles device'
        sc.cycles.device = 'GPU'
    for view in args.views:
        frame(view)
        hidden = []
        shifted = {}
        def hide(obj):
            if not obj.hide_render:
                obj.hide_render = True
                hidden.append(obj)
        def change(name,attribute,axis,amount):
            o = bpy.data.objects[name]
            shifted[o,attribute] = getattr(o,attribute).copy()
            getattr(o,attribute)[axis] += amount
        if view in ('exchange','service'):
            for obj in bpy.data.objects:
                if obj.users_collection[0].name.startswith('16'):
                    hide(obj)
            for obj in bpy.data.objects['canopy_hatch'].children_recursive:
                hide(obj)
        if view=='exchange':
            for obj in bpy.data.objects:
                if obj.users_collection[0].name.startswith('46'):
                    hide(obj)
            bpy.data.objects['pack_left']['unplug_mm'] = 8.
            bpy.data.objects['pack_left'].update_tag()
            change('pack_left','location',2,.275)
        if view=='deflection':
            change('rudder_hinge','rotation_euler',2,.42)
            for tag in ('right','left'):
                change('elevator_'+tag+'_hinge','rotation_euler',0,-.34)
        if view=='servobay':
            for obj in bpy.data.objects:
                if obj.name.startswith(('Inspection seal','Servo access','Flexible boot','Hatch screw','Hatch slot')):
                    hide(obj)
        sc.render.filepath = str(args.out / (view+'.jpg'))
        bpy.ops.render.render(write_still=True)
        if view=='exchange':
            bpy.data.objects['pack_left']['unplug_mm'] = 0.
            bpy.data.objects['pack_left'].update_tag()
        for obj in hidden:
            obj.hide_render = False
        for (o,attribute),value in shifted.items():
            setattr(o,attribute,value)
        bpy.context.view_layer.update()


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--out',type=Path,default=Path.cwd())
    ap.add_argument('--reuse',action='store_true')
    ap.add_argument('--audit',action='store_true')
    ap.add_argument('--gpu',choices=['CUDA','OPTIX'])
    ap.add_argument('--width',type=int,default=1920)
    ap.add_argument('--samples',type=int,default=20)
    ap.add_argument('views',nargs='*')
    args = ap.parse_args(sys.argv[sys.argv.index('--')+1:])
    args.out = args.out.resolve()
    args.out.mkdir(parents=True,exist_ok=True)
    path = str(args.out / 'Aria-27.blend')
    if not args.reuse:
        import drive, gear, systems
        studio.init()
        drive.build()
        front = bpy.data.objects['propeller']
        studio.follow(bpy.data.objects['propeller_rear'],front,1,-1)
        studio.follow(bpy.data.objects['motor_rotor'],front,1,3.875)
        gear.build()
        import body, wings
        body.build()
        wings.build()
        systems.build()
        studio.finish_cuts()
        setup()
        bpy.context.preferences.filepaths.save_version = 0
        bpy.ops.wm.save_as_mainfile(filepath=path,compress=True)
    bpy.ops.wm.open_mainfile(filepath=path)
    layers = bpy.context.scene.view_layers
    assert len(layers)==4 and bpy.context.view_layer == layers[0]
    for layer in layers:
        print(layer.name, len(layer.objects), "objects", flush=True)
        assert layer.objects.get('airplane') and layer.objects.get('propeller')
    assert len(layers[0].objects)>len(layers[1].objects)>len(layers[2].objects)
    if args.audit:
        import audit
        report = audit.check(args.out / 'audit.json')
        assert not report['findings'], 'Inspect audit.json for mesh defects'
        assert report['totals']['contact_components'] == 1, 'Inspect loose assemblies'
        size = report['bounds_mm']['size']
        assert abs(size[0]-studio.DESIGN['span']) < .01
        assert abs(size[1]-studio.DESIGN['length']) < .01
        for rotor, station in [('propeller',44),('propeller_rear',92)]:
            x,s,z = report['pivots_mm'][rotor]
            assert max(abs(x),abs(s-station),abs(z)) < .001
    if args.views:
        render(args)


if __name__ == '__main__':
    main()
