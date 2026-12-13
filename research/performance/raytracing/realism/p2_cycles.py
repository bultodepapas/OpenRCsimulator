"""V1c independent one-bounce reference. Use Blender 5.2.2 in a disposable process."""
import json
from pathlib import Path
import sys
import tempfile

import bpy
import numpy as np


def surface(kind, color, roughness=0.0):
    material = bpy.data.materials.new(kind)
    material.use_nodes = True
    tree = material.node_tree
    tree.nodes.clear()
    shader = tree.nodes.new("ShaderNode" + kind)
    shader.inputs["Color"].default_value = (*color, 1.0)
    if kind == "BsdfAnisotropic":
        shader.distribution = "GGX"
        shader.inputs["Roughness"].default_value = roughness
    out = tree.nodes.new("ShaderNodeOutputMaterial")
    tree.links.new(shader.outputs[0], out.inputs["Surface"])
    return material


def setup():
    scene = bpy.data.scenes.new("V1c")
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.use_denoising = False
    scene.cycles.use_adaptive_sampling = False
    scene.cycles.max_bounces = 2
    scene.cycles.sample_clamp_indirect = 0.0
    scene.cycles.pixel_filter_type = "BOX"
    render = scene.render
    render.resolution_x, render.resolution_y = 1920, 1080
    render.resolution_percentage = 100
    render.threads_mode, render.threads = "FIXED", 6
    render.use_border = render.use_crop_to_border = True
    render.border_min_y = 532 / 1080
    render.border_max_y = 548 / 1080
    render.image_settings.file_format = "OPEN_EXR"
    render.image_settings.color_mode = "RGB"
    render.image_settings.color_depth = "32"
    scene.world = bpy.data.worlds.new("Unit sky")
    scene.world.use_nodes = True
    sky = scene.world.node_tree.nodes.get("Background")
    sky.inputs["Color"].default_value = (1, 1, 1, 1)
    sky.inputs["Strength"].default_value = 1.0
    camera = bpy.data.cameras.new("Down")
    camera.type = "ORTHO"
    camera.ortho_scale = 6.4
    scene.camera = bpy.data.objects.new("Camera", camera)
    scene.collection.objects.link(scene.camera)
    scene.camera.location = (0, 0, 4)

    def block(center, size, material, camera_visible):
        x, y, z = (a / 2 for a in size)
        verts = [(i*x, j*y, k*z) for k in [-1, 1] for j in [-1, 1] for i in [-1, 1]]
        mesh = bpy.data.meshes.new("Block")
        mesh.from_pydata(verts, [], [(0, 2, 3, 1), (4, 5, 7, 6), (0, 1, 5, 4),
                                     (2, 6, 7, 3), (0, 4, 6, 2), (1, 3, 7, 5)])
        mesh.materials.append(material)
        obj = bpy.data.objects.new("Block", mesh)
        scene.collection.objects.link(obj)
        obj.location = center
        obj.visible_camera = camera_visible

    white = (1, 1, 1)
    materials = [surface("BsdfDiffuse", rgb) for rgb in
                 [(0.18,)*3, white, (0.8,0.1,0.05), (0.1,0.7,0.05), (0.05,0.1,0.8)]]
    materials += [surface("BsdfAnisotropic", white, r) for r in (0.0,0.1,0.25,0.4)]
    materials.append(surface("Emission", (2,0.5,0.125)))
    for i, material in enumerate(materials):
        block(((i - 4.5)*0.64, 0, -0.01), (0.64,3.6,0.02), material, True)
    black = surface("BsdfDiffuse", (0,0,0))
    block((-2.56,0,0.61), (1.28,2.0,0.02), black, False)
    block((-3.19,0,0.3), (0.02,2.0,0.6), black, False)
    block((0.32,0,0.51), (0.04,1.0,0.02), black, False)
    block((1.6,0,0.81), (0.24,1.0,0.02), black, False)
    return scene


def reference(destination):
    scene = setup()
    report = dict(blender=bpy.app.version_string, resolution=[1920,1080],
                  crop=[0,532,1920,16], space="linear Rec.709", batches=[])
    with tempfile.TemporaryDirectory() as tmp:
        for seed, samples in ((17,64), (73,256), (121,256)):
            scene.cycles.seed, scene.cycles.samples = seed, samples
            path = str(Path(tmp) / "strip.exr")
            scene.render.filepath = path
            bpy.ops.render.render(scene=scene.name, write_still=True)
            image = bpy.data.images.load(path, check_existing=False)
            if tuple(image.size) != (1920,16):
                raise RuntimeError(f"Unexpected crop {tuple(image.size)}")
            linear = np.empty(1920*16*4, dtype=np.float32)
            image.pixels.foreach_get(linear)
            bpy.data.images.remove(image)
            rgb = linear.reshape(16,1920,4)[:,:,:3]
            if not np.isfinite(rgb).all():
                raise RuntimeError("Nonfinite reference")
            # 16x8 interior patches spanning left flank, centre and right flank.
            patches = [rgb[4:12,x-8:x+8].mean(axis=(0,1), dtype=np.float64).tolist()
                       for i in range(10) for x in (192*i+48,192*i+96,192*i+144)]
            report["batches"].append(dict(seed=seed, samples=samples, patches=patches))
    with Path(destination).open("x", encoding="utf-8") as stream:
        json.dump(report, stream, indent=2)
        stream.write("\n")


if __name__ == "__main__":
    reference(sys.argv[sys.argv.index("--") + 1])
