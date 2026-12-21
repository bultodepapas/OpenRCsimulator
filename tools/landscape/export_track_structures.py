"""Author the Club tunnel and bridge as single-surface meshes in Blender 5.3.

blender -b --factory-startup --disable-autoexec --python-exit-code 1 \
    --python tools/landscape/export_track_structures.py -- <output-directory>

The optional --blend flag saves an editable assembly beside the GLBs. Only
the two GLBs ship. Colours encode part IDs for the Godot track shaders.
"""

import argparse
from math import cos, pi, sin
from pathlib import Path
import sys

import bpy
from mathutils import Vector


STONE, WEB, SHEET, STEEL = (0, 0, 0), (1, 0, 0), (0, 1, 0), (0, 0, 1)
PAINT, CONDUIT, BRACE, LAMP = (1, 1, 0), (0, 1, 1), (1, 0, 1), (1, 1, 1)


class Assembly:
    """Extrude stock profiles in track-local metres, with Y up in the game."""

    def __init__(self):
        self.vertices = []
        self.faces = []
        self.tags = []
        self.parts = 0

    def rail(self, start, end, width, depth, tag, bevel=0, tube=False):
        start, end = Vector(start), Vector(end)
        axis = (end - start).normalized()
        normal = Vector((0, 0, 1)) if abs(axis.z) < 0.99 else Vector((1, 0, 0))
        across = normal.cross(axis).normalized()
        normal = axis.cross(across)
        w, h = width / 2, depth / 2
        if tube:
            loop = [(w * cos(i * pi / 4), h * sin(i * pi / 4)) for i in range(8)]
        elif bevel:
            b = bevel
            loop = [
                (-w + b, -h),
                (w - b, -h),
                (w, -h + b),
                (w, h - b),
                (w - b, h),
                (-w + b, h),
                (-w, h - b),
                (-w, -h + b),
            ]
        else:
            loop = [(-w, -h), (w, -h), (w, h), (-w, h)]
        count = len(loop)
        base = len(self.vertices)
        for origin in (start, end):
            for u, v in loop:
                x, y, z = origin + u * across + v * normal
                self.vertices.append((x, -z, y))
                self.tags.append((*tag, 1.0))
        self.faces.append(tuple(reversed(range(base, base + count))))
        self.faces.append(tuple(range(base + count, base + 2 * count)))
        for i in range(count):
            a, b = base + i, base + (i + 1) % count
            self.faces.append((a, b, b + count, a + count))
        self.parts += 1

    def box(self, x, y, z, length, height, depth, tag, bevel=0):
        self.rail((x - length / 2, y, z), (x + length / 2, y, z), height, depth, tag, bevel)

    def mesh(self, name, budget):
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata(self.vertices, [], self.faces)
        if mesh.validate():
            raise ValueError(f"Malformed faces in {name}")
        mesh.update()
        colors = mesh.color_attributes.new(name="Parts", type="BYTE_COLOR", domain="POINT")
        for item, tag in zip(colors.data, self.tags):
            item.color = tag
        obj = bpy.data.objects.new(name, mesh)
        bpy.context.collection.objects.link(obj)
        triangles = sum(len(p.vertices) - 2 for p in mesh.polygons)
        print(f"{name}: {self.parts} pieces, {triangles} triangles")
        if triangles > budget:
            raise ValueError(f"{name} exceeded {budget} triangles")
        return obj


def tunnel():
    """6 m gallery. Keep the entire road aperture clear to Y = 1.86 m."""
    a = Assembly()
    # Recessed precast panels, pilasters, corner protectors and amber conduits.
    for side in (-1, 1):
        a.box(side * 2.52, 0.915, 0, 0.366, 1.89, 5.96, STONE)
        for i in range(-2, 3):
            z = i * 1.46
            a.box(side * 2.52, 0.915, z, 0.42, 1.89, 0.16, PAINT if abs(i) == 2 else WEB, 0.018)
        for x in (2.322, 2.718):
            a.rail((side * x, 1.47, -2.91), (side * x, 1.47, 2.91), 0.024, 0.024, CONDUIT, tube=True)
        a.box(side * 2.52, 1.997, 0, 0.42, 0.274, 5.78, STEEL)
    # Side drainage below the road and an unbroken steel liner at the soffit.
    a.box(1.82, -0.001, 0, 1.08, 0.008, 6.0, STEEL)
    a.box(0, 1.88, 0, 4.62, 0.038, 5.84, STEEL)
    a.box(0, 2.006, 0, 4.62, 0.214, 5.78, WEB)
    a.box(0, 2.134, 0, 5.46, 0.052, 5.72, SHEET)
    # Caps sit flush with the roof. The diagonal members stand proud of the web.
    for side in (-1, 1):
        z = side * 2.925
        a.box(0, 2.01, z, 5.46, 0.24, 0.056, WEB)
        for y in (1.88, 2.14):
            a.box(0, y, side * 2.93, 5.46, 0.04, 0.14, STEEL, 0.007)
        for i in range(18):
            x = -2.70 + 0.30 * i
            dy = 0.114 if i % 2 else -0.114
            a.rail((x, 2.01 + dy, side * 2.968), (x + 0.30, 2.01 - dy, side * 2.968), 0.035, 0.038, BRACE)
        for i in range(-2, 3):
            a.box(i * 1.20, 2.01, side * 2.977, 0.068, 0.22, 0.046, STEEL)
    for z in (-2.19, -0.73, 0.73, 2.19):
        for side in (-1, 1):
            a.box(side * 1.35, 1.881, z, 1.06, 0.041, 0.168, WEB)
            a.box(side * 1.35, 1.868, z, 0.94, 0.016, 0.095, LAMP)
    return a.mesh("QuarryTunnel", 1500)


def bridge():
    """8.6 m timber span with boxed stringers and replaceable rub rails."""
    a = Assembly()
    a.box(0, -0.034, 0, 8.6, 0.068, 3.44, STONE)
    for side in (-1, 1):
        z = side * 1.66
        a.box(0, 0.078, z, 8.60, 0.096, 0.092, WEB)
        a.box(0, 0.158, z, 8.60, 0.064, 0.120, PAINT, 0.012)
        a.box(0, 0.015, z, 8.60, 0.030, 0.120, STEEL)
        for i in range(-4, 5):
            a.box(i * 1.055, 0.078, z, 0.078, 0.104, 0.120, BRACE)
        for i in range(16):
            x = (i - 8) * 0.5275
            dy = 0.052 if i % 2 else -0.052
            a.rail(
                (x, 0.078 + dy, side * 1.709), (x + 0.5275, 0.078 - dy, side * 1.709), 0.021, 0.018, BRACE
            )
    for i in range(-2, 3):
        z = i * 0.815
        a.box(0, -0.111, z, 8.60, 0.086, 0.056, WEB)
        a.box(0, -0.167, z, 8.60, 0.026, 0.18, STEEL)
    for i in range(-4, 5):
        a.box(i * 1.055, -0.109, 0, 0.095, 0.082, 3.42, BRACE)
    return a.mesh("ClubBridge", 1150)


def save_workshop(structures, path):
    """Keep material selections editable without splitting the exported surface."""
    swatches = {
        STONE: ("Concrete", (0.43, 0.39, 0.33)),
        WEB: ("Painted web", (0.05, 0.10, 0.11)),
        SHEET: ("Standing seam", (0.09, 0.24, 0.24)),
        STEEL: ("Iron", (0.08, 0.10, 0.13)),
        PAINT: ("Hazard guards", (0.95, 0.39, 0.03)),
        CONDUIT: ("Conduit", (0.64, 0.24, 0.02)),
        BRACE: ("Galvanised brace", (0.46, 0.51, 0.48)),
        LAMP: ("Light strip", (1.0, 0.95, 0.8)),
    }
    structures[1].location = (8, 0, 1.195)
    for obj in structures:
        mesh = obj.data
        colors = mesh.color_attributes["Parts"].data
        slots = {}
        for face in mesh.polygons:
            tag = tuple(colors[face.vertices[0]].color[:3])
            if tag not in slots:
                name, rgb = swatches[tag]
                if obj == structures[1] and tag == STONE:
                    name, rgb = "Planks", (0.44, 0.23, 0.10)
                mat = bpy.data.materials.get(name) or bpy.data.materials.new(name)
                mat.diffuse_color = (*rgb, 1)
                slots[tag] = len(mesh.materials)
                mesh.materials.append(mat)
            face.material_index = slots[tag]
    for area in bpy.context.screen.areas:
        if area.type == "VIEW_3D":
            view = area.spaces.active
            view.shading.color_type = "MATERIAL"
            view.shading.show_cavity = True
            view.overlay.show_overlays = False
            view.region_3d.view_location = (4.7, 0, 1)
            view.region_3d.view_distance = 16
    bpy.ops.wm.save_as_mainfile(filepath=str(path))


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("output", type=Path)
    parser.add_argument("--blend", action="store_true")
    args = parser.parse_args(sys.argv[sys.argv.index("--") + 1 :])
    args.output.mkdir(parents=True, exist_ok=True)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    structures = [tunnel(), bridge()]
    for obj in structures:
        obj.select_set(True)
        bpy.context.view_layer.objects.active = obj
        result = bpy.ops.export_scene.gltf(
            filepath=str(args.output / (obj.name + ".glb")),
            export_format="GLB",
            use_selection=True,
            export_apply=True,
            export_animations=False,
            export_materials="NONE",
            export_vertex_color="ACTIVE",
            export_all_vertex_colors=True,
        )
        if "FINISHED" not in result:
            raise RuntimeError(f"Failed to export {obj.name}")
        obj.select_set(False)
    if args.blend:
        save_workshop(structures, args.output / "ClubStructures.blend")


if __name__ == "__main__":
    main()
