"""Assemble the Impulso XL master in Blender 5.2.2 LTS."""
import argparse
from math import atan, cos, pi, sin, tau
from pathlib import Path
import sys

import bpy
from mathutils import Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
sys.dont_write_bytecode = True

import avionics
import body
import controls
import drive
import finish
import gear
import tail
import wings
import workshop as g

VIEWS = {
    "Flight": ((-1.68, -1.53, 1.34), (0, .633, -.016), 1.90),
    "Frame": ((-1.64, -1.17, 1.67), (0, .655, 0), 1.95),
    "Bay": ((-.36, -.145, .89), (0, .445, .02), .61),
    "Drive": ((-.51, -.21, .28), (0, .145, -.012), .43),
    "Parked": ((-3, 0, .035), (0, .783, -.03), 1.88),
    "Prop": ((-.17, -.82, .1), (.045, .045, .054), .48),
    "LED_Side": ((-3, 0, .04), (0, .783, -.03), 1.82),
    "Profile": ((-3, 0, .04), (0, .783, -.03), 1.82),
    "Plan": ((0, 0, 3), (0, .79, 0), 3.12),
    "Belly": ((-1, -.85, -2), (0, .63, 0), 2.58),
    "Port": ((-1.2, 2, 1), (0, .68, -.01), 2.32),
    "Tail": ((-.72, .34, .46), (0, 1.284, .01), .86),
    "Cooling": ((-.45, -.55, .27), (0, .16, .011), .46),
    "Servo": ((-.38, -.056, .46), (0, 1.11, -.001), .34),
    "LED_Belly": ((-.60, -.69, -2.1), (0, .7, 0), 2.78),
    "Front": ((0, -3, .10), (0, .61, -.025), 1.8),
    "Aft": ((0, 3, .02), (0, .7, -.02), 1.8),
    "Starboard": ((3, 0, .04), (0, .783, -.03), 1.82),
    "Hinge": ((.46, .13, -.28), (.37, .59, 0), .34),
    "Cutaway": ((-1.68, -1.53, 1.34), (0, .633, -.016), 1.90),
    "LED": ((-1.68, -1.53, 1.34), (0, .633, -.016), 1.90),
}


def studio(scene):
    world = scene.world = bpy.data.worlds.new("Hangar")
    world.node_tree.nodes["Background"].inputs[0].default_value = (.48, .55, .7, 1)
    world.node_tree.nodes["Background"].inputs[1].default_value = .55
    kit = g.collection("05  •  Studio")
    for name, pos, energy, width, height, color in [
            ("Softbox", (1.4, -.8, 2.4), 110, 2.3, 1, (1, .93, .83)),
            ("Strip", (-1.2, 1, 1.8), 93, 2.6, .48, (.77, .89, 1)),
            ("Kicker", (.5, 2.8, .7), 72, 1.5, .55, (1, .86, .67)),
            ("Front fill", (-.2, -1.6, .45), 39, 1.4, .8, (.75, .87, 1)),
            ("Bounce", (-.3, .5, -1.8), 54, 1.8, 1.4, (1, 1, 1))]:
        light = bpy.data.lights.new(name, "AREA")
        light.energy = energy
        light.shape = 'RECTANGLE'
        light.size = width
        light.size_y = height
        light.color = color
        ob = bpy.data.objects.new(name, light)
        g.collection("06  •  Softboxes").objects.link(ob)
        ob.location = (-pos[0], -pos[1], pos[2])
        ob.rotation_euler = (Vector((0, -.55, 0))-ob.location).to_track_quat("-Z", "Y").to_euler()
    for name, (offset, target, width) in VIEWS.items():
        cam = bpy.data.cameras.new(name)
        ob = bpy.data.objects.new(name, cam)
        kit.objects.link(ob)
        ob.location = g.axes(target)+g.axes(offset)
        ob.rotation_euler = (-g.axes(offset)).to_track_quat("-Z", "Y").to_euler()
        if name == "Plan":
            ob.rotation_euler.rotate_axis("Z", pi)
        if name == "Parked":
            ob.rotation_euler.rotate_axis("Z", atan(.110))
        cam.type = "ORTHO"
        cam.ortho_scale = width
        cam.clip_start = .002
        cam.display_size = .08
    scene.camera = bpy.data.objects["Flight"]
    # A sloping tabletop puts the tyres on the floor without altering the rig.
    plane = bpy.data.meshes.new("Sweep")
    plane.from_pydata([(x, y, -.2873 + .110*(-y-.263)) for x, y in
                       ((-10, -10), (10, -10), (10, 10), (-10, 10))], [], [(0, 1, 2, 3)])
    plane.materials.append(g.materials["slate"])
    floor = bpy.data.objects.new("Floor", plane)
    kit.objects.link(floor)
    kit.hide_viewport = True
    g.collection("06  •  Softboxes").hide_viewport = True
    scene.render.engine = 'CYCLES'
    scene.cycles.samples = 24
    scene.cycles.max_bounces = 6
    scene.cycles.transparent_max_bounces = 10
    scene.cycles.use_denoising = True
    scene.render.resolution_x, scene.render.resolution_y = 1920, 1080
    scene.render.image_settings.file_format = 'PNG'
    scene.view_settings.view_transform = 'AgX'
    scene.view_settings.look = 'AgX - Medium High Contrast'
    scene.view_settings.exposure = -.34
    for area in bpy.context.screen.areas:
        if area.type != "VIEW_3D":
            continue
        space = area.spaces.active
        space.region_3d.view_location = (0, -.65, 0)
        space.region_3d.view_distance = 2.35
        space.region_3d.view_rotation = scene.camera.rotation_euler.to_quaternion()
        space.region_3d.view_perspective = 'ORTHO'
        space.overlay.show_overlays = False
        space.shading.color_type = 'TEXTURE'
        space.shading.show_cavity = True
        space.shading.cavity_type = 'WORLD'
        space.clip_start = .001


def projection_guides():
    """Optional viewport-only reference envelopes. These do not model airflow."""
    group = g.collection("08  •  Propeller projections")
    group.hide_viewport = True
    group.hide_render = True
    for radius, colour in [(g.D["propeller"]/2, (.3, .81, 1, 1)), (150, (1, .42, .12, 1))]:
        curve = bpy.data.curves.new(f"Axial projection • R{radius:g} mm", 'CURVE')
        curve.dimensions = '3D'
        def line(points, loop=False):
            poly = curve.splines.new('POLY')
            poly.points.add(len(points)-1)
            for pt, xyz in zip(poly.points, points):
                pt.co = (*xyz, 1)
            poly.use_cyclic_u = loop
        def point(i, y):
            return g.axes((radius*cos(i*tau/96), y, radius*sin(i*tau/96)))*.001
        for y in (45, 609, 1210, 1585):
            line([point(i, y) for i in range(96)], True)
        for i in range(0, 96, 12):
            line([point(i, 45), point(i, 1585)])
        ob = bpy.data.objects.new(curve.name, curve)
        ob.parent = g.nodes["airplane"]
        ob.color = colour
        ob.show_in_front = True
        group.objects.link(ob)


def scenes(scene):
    # Alternate scenes share mesh and material datablocks. Hide by layer so the
    # model can be edited once and checked in any of the three presentations.
    scene.name = "01  •  Impulso XL"
    for label, camera, hidden in [
            ("02  •  Bare frame", "Frame", {"01  •  Covering and fairings"}),
            ("03  •  Cutaway", "Cutaway", {"Wing film L", "Edge fences L", "Canopy", "Cowl", "Service hatch", "Body film"}),
            ("04  •  Electronics", "Bay", {"Canopy", "Cowl", "Service hatch"}),
            ("05  •  Internal LEDs", "LED", {"06  •  Softboxes"})]:
        new = scene.copy()
        new.use_fake_user = True
        new.name = label
        new.camera = bpy.data.objects[camera]
        if camera == "LED":
            new.world = scene.world.copy()
            new.world.node_tree.nodes["Background"].inputs[1].default_value = .055
            lamps = bpy.data.collections.new("07  •  Night lighting")
            lamps.hide_viewport = True
            new.collection.children.link(lamps)
            def lamp(pos, power, color, size):
                data = bpy.data.lights.new("Diffuser", "POINT")
                data.energy = power
                data.color = color
                data.shadow_soft_size = size
                ob = bpy.data.objects.new("Night light", data)
                lamps.objects.link(ob)
                ob.location = (-pos[0], -pos[1], pos[2])
            for ob in g.groups["LED rails"].objects:
                if "SMD" in ob.name:
                    power, colour = .36, (1, .84, .6)
                elif ob.name.startswith("Luminous diode"):
                    power, colour = .008, (1, .42, .31)
                elif ob.name.startswith("Aft diode"):
                    power, colour = .46, (1, .27, .17)
                else:
                    continue
                pos = ob.matrix_world.translation
                lamp((-pos.x, -pos.y, pos.z), power, colour, .011)
            lamp((-1.7, 1.9, 1.5), 85, (.38, .56, 1), .7)
            lamp((1, -.7, 1.4), 36, (.6, .75, 1), .55)
        def visit(layer):
            if layer.collection.name in hidden:
                layer.exclude = True
            for child in layer.children:
                visit(child)
        visit(new.view_layers[0].layer_collection)


def build(out, export):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.unit_settings.system = 'METRIC'
    scene.unit_settings.length_unit = 'MILLIMETERS'
    g.rig()
    finish.set_up(out/"print")
    body.build()
    wings.build()
    tail.build()
    drive.build(g)
    gear.build(g)
    avionics.build(g)
    controls.build(g)
    bpy.context.view_layer.update()
    if export:
        bpy.ops.export_scene.gltf(filepath=str(out/"Impulso-XL.glb"), export_format="GLB",
                                  export_apply=True, export_yup=True, export_animations=False,
                                  export_cameras=False, export_lights=False)
    finish.grain()
    studio(scene)
    projection_guides()
    scenes(scene)
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=str(out/"Impulso-XL.blend"), compress=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("directory", type=Path)
    parser.add_argument("--glb", action="store_true")
    args = parser.parse_args(sys.argv[sys.argv.index("--")+1:])
    build(args.directory.resolve(), args.glb)
