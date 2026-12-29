"""Render named cameras from the saved master without changing it."""
from pathlib import Path
import sys
import bpy

out, width, samples, *views = sys.argv[sys.argv.index("--")+1:]
for name in views:
    index = {"Frame": 1, "Drive": 1, "Cutaway": 2, "Bay": 3, "LED": 4, "LED_Belly": 4, "LED_Side": 4, "Servo": 3}.get(name, 0)
    scene = bpy.data.scenes[index]
    scene.camera = bpy.data.objects[name]
    scene.cycles.samples = int(samples)
    scene.render.resolution_x = int(width)
    scene.render.resolution_y = int(width)*9//16
    scene.render.filepath = str(Path(out).resolve() / (name+".png"))
    bpy.data.objects["Floor"].hide_render = name in {
        "Aft", "Front", "Profile", "Starboard", "Belly", "LED_Belly", "LED_Side", "Hinge"}
    bpy.ops.render.render(write_still=True, scene=scene.name)
