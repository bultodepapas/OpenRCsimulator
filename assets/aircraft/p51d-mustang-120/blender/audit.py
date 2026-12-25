"""Renders the open scene from fixed views to judge its surfaces: blender -b scene.blend --python audit.py -- <folder> <mode> [view ...]

Modes: `stripes` colors each point by the direction of its reflection, so bands break wherever the surface is not smooth;
`clay` shows form alone; `metal` polishes the bare skin. Needs a scene saved by `build.py --blend`."""
import math
import os
import sys

import bpy
from mathutils import Vector

# Camera, target (app frame: metres, x right, y up, z aft) and field of view in degrees.
VIEWS = {
    "side": ((-4.5, .05, .55), (0, .03, .55), 24), "front": ((-1.9, .55, -2.0), (0, 0, .25), 30), "rear": ((-1.7, .75, 2.6), (0, .03, .7), 30),
    "canopy": ((-.75, .42, -.75), (0, .13, .30), 24), "canopy_side": ((-1.8, .16, .40), (0, .14, .40), 20), "canopy_rear": ((-.7, .45, 1.35), (0, .12, .40), 26),
    "root": ((-.95, .35, -.55), (-.18, -.05, .25), 32), "fillet": ((-.75, .22, 1.05), (-.13, -.12, .62), 30), "belly": ((-.9, -.75, -.35), (0, -.18, .2), 34),
    "scoop": ((-1.2, -.12, .75), (0, -.17, .75), 40), "tail": ((-.8, .35, 1.05), (0, .09, 1.42), 28), "fin_root": ((-.55, .30, 1.80), (0, .16, 1.45), 20),
}


def blender(p):
    return Vector((p[0], -p[2], p[1]))


def material(name, metallic=0.0, roughness=.6, color=(.55, .56, .58, 1)):
    m = bpy.data.materials.new(name)
    p = m.node_tree.nodes["Principled BSDF"]
    p.inputs["Metallic"].default_value, p.inputs["Roughness"].default_value, p.inputs["Base Color"].default_value = metallic, roughness, color
    return m


def stripes():
    """Black and white bands over the elevation of the reflected ray."""
    m = bpy.data.materials.new("stripes")
    t = m.node_tree
    t.nodes.clear()

    def math_node(op, source, value=None):
        n = t.nodes.new("ShaderNodeMath")
        n.operation = op
        t.links.new(source, n.inputs[0])
        if value is not None:
            n.inputs[1].default_value = value
        return n.outputs[0]
    split = t.nodes.new("ShaderNodeSeparateXYZ")
    t.links.new(t.nodes.new("ShaderNodeTexCoord").outputs["Reflection"], split.inputs[0])
    band = math_node("GREATER_THAN", math_node("FRACT", math_node("MULTIPLY", math_node("ARCSINE", split.outputs[2]), 18 / math.pi)), .5)
    glow, out = t.nodes.new("ShaderNodeEmission"), t.nodes.new("ShaderNodeOutputMaterial")
    t.links.new(band, glow.inputs[0])
    t.links.new(glow.outputs[0], out.inputs[0])
    return m


def sky(scene):
    """Green ground, bright horizon, blue sky: enough for a metal skin to show its shape."""
    w = scene.world = bpy.data.worlds.new("audit")
    t = w.node_tree
    split, scale, ramp = (t.nodes.new(k) for k in ("ShaderNodeSeparateXYZ", "ShaderNodeMapRange", "ShaderNodeValToRGB"))
    t.links.new(t.nodes.new("ShaderNodeTexCoord").outputs["Generated"], split.inputs[0])
    scale.inputs[1].default_value = -1
    t.links.new(split.outputs[2], scale.inputs[0])
    t.links.new(scale.outputs[0], ramp.inputs[0])
    t.links.new(ramp.outputs[0], t.nodes["Background"].inputs[0])
    ends = ramp.color_ramp.elements
    ends[0].color, ends[1].color = (.06, .09, .04, 1), (.10, .22, .5, 1)
    for at, color in ((.495, (.16, .2, .09, 1)), (.505, (.75, .85, .95, 1)), (.62, (.35, .55, .85, 1))):
        ends.new(at).color = color


def main():
    folder, mode, *names = sys.argv[sys.argv.index("--") + 1:]
    scene = bpy.context.scene
    skin = {"stripes": stripes, "clay": lambda: material("clay"), "metal": lambda: material("metal", 1, .16, (.8, .81, .83, 1))}[mode]()
    for ob in scene.objects:
        for slot in ob.material_slots:
            if mode != "metal" or slot.material.name.startswith("skin"):
                slot.material = skin
    sky(scene)
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sun.data.energy, sun.rotation_euler = (0 if mode == "stripes" else 3), (math.radians(40), math.radians(-25), 0)
    camera = scene.camera = bpy.data.objects.new("camera", bpy.data.cameras.new("camera"))
    camera.data.clip_start = .01
    for ob in (sun, camera):
        scene.collection.objects.link(ob)
    r = scene.render
    r.engine, r.resolution_x, r.resolution_y, r.image_settings.file_format = "CYCLES", 1400, 800, "PNG"
    scene.view_settings.view_transform = "Standard"
    scene.cycles.samples, scene.cycles.use_denoising = (12, False) if mode == "stripes" else (48, True)
    devices = bpy.context.preferences.addons["cycles"].preferences
    for kind in ("OPTIX", "METAL"):
        try:
            devices.compute_device_type = kind
        except TypeError:  # this build does not offer the interface
            continue
        devices.get_devices()
        if any(d.type == kind for d in devices.devices):
            for d in devices.devices:
                d.use = d.type == kind
            scene.cycles.device = "GPU"
            break
    for name in names or VIEWS:
        eye, target, view = VIEWS[name]
        camera.location = blender(eye)
        camera.rotation_euler = (blender(target) - blender(eye)).to_track_quat("-Z", "Y").to_euler()
        camera.data.angle = math.radians(view)
        r.filepath = os.path.join(os.path.abspath(folder), name + ".png")
        bpy.ops.render.render(write_still=True)


main()
