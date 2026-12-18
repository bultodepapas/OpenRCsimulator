"""MGS-16: Variants-picker thumbnails, one per Mega Stick airframe, rendered from a GLB named by its catalog ID.

    blender -b --factory-startup -P research/mega-stick/render_thumbnails.py -- \
        app/assets/aircraft/mega-stick/thumbnails app/assets/exploration/mega-stick/<catalog id>.glb [...]

The committed cards come from the exploration packs: full detail, the main gear as the flight model flies it, and none
of the Low tier's baked-skin streaks (MGS-04). The covering reads as translucent film over the structure.

Writes <out dir>/<glb stem>.png: 480 x 300, transparent background, Cycles on the CPU (no GPU needed), the same
camera, light and framing rule for every airframe so the cards compare wing shape and placement. The view is from
above the left wing, ahead of it, so sweep, span and the second wing read at card size.
"""

import math
import sys
from pathlib import Path

import bpy
from mathutils import Vector

WIDTH, HEIGHT = 480, 300
SAMPLES = 24
AZIMUTH_DEG = -50.0  # from the nose towards the pilot's left
ELEVATION_DEG = 32.0
MARGIN = 1.06


def bounds(objects):
    corners = [o.matrix_world @ Vector(c) for o in objects for c in o.bound_box]
    low = Vector(min(c[i] for c in corners) for i in range(3))
    high = Vector(max(c[i] for c in corners) for i in range(3))
    return low, high


def render(glb: Path, out: Path) -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(glb))
    meshes = [o for o in bpy.data.objects if o.type == "MESH"]
    low, high = bounds(meshes)
    centre = (low + high) / 2
    radius = (high - low).length / 2
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = SAMPLES
    scene.cycles.use_denoising = True
    scene.render.resolution_x, scene.render.resolution_y = WIDTH, HEIGHT
    scene.render.film_transparent = True
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA"
    scene.view_settings.view_transform = "AgX"
    world = bpy.data.worlds.new("thumbnail")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (0.75, 0.8, 0.9, 1.0)
    world.node_tree.nodes["Background"].inputs[1].default_value = 1.2
    scene.world = world
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sun.data.energy = 6.0
    sun.data.angle = math.radians(8)
    sun.rotation_euler = (math.radians(35), 0.0, math.radians(-30))
    scene.collection.objects.link(sun)
    # glTF import: nose +Y, pilot's right +X, up +Z.
    az, el = math.radians(AZIMUTH_DEG), math.radians(ELEVATION_DEG)
    direction = Vector((math.sin(az) * math.cos(el), math.cos(az) * math.cos(el), math.sin(el)))
    camera = bpy.data.objects.new("camera", bpy.data.cameras.new("camera"))
    camera.data.type = "ORTHO"
    camera.data.sensor_fit = "HORIZONTAL"
    camera.location = centre + direction * radius * 4
    camera.rotation_euler = (-direction).to_track_quat("-Z", "Y").to_euler()
    # Fit the projected bounds: corners in camera space, the wider of width and height x aspect.
    to_camera = camera.matrix_basis.inverted()
    corners = [to_camera @ (o.matrix_world @ Vector(c)) for o in meshes for c in o.bound_box]
    xs, ys = [c.x for c in corners], [c.y for c in corners]
    camera.location += camera.matrix_basis.to_3x3() @ Vector(((max(xs) + min(xs)) / 2, (max(ys) + min(ys)) / 2, 0))
    camera.data.ortho_scale = max(max(xs) - min(xs), (max(ys) - min(ys)) * WIDTH / HEIGHT) * MARGIN
    scene.collection.objects.link(camera)
    scene.camera = camera
    scene.render.filepath = str(out)
    bpy.ops.render.render(write_still=True)
    print("THUMBNAIL", out)


def main() -> None:
    args = sys.argv[sys.argv.index("--") + 1:]
    out_dir = Path(args[0])
    out_dir.mkdir(parents=True, exist_ok=True)
    for glb in map(Path, args[1:]):
        render(glb, out_dir / (glb.stem + ".png"))


main()
