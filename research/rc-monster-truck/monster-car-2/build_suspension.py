"""Blender 5.2.2. Local dimensions in mm from the delivered nitro shock and pushrod rig."""

import sys
import tempfile
from math import cos, sin, tau
from pathlib import Path

import bmesh
import bpy

TARGET = Path(__file__).resolve().parents[3] / "app/assets/vehicles/monster-car-2/nitro_suspension.glb"
GRAPHITE = (0.032, 0.043, 0.055, 1)
TURNED = (0.65, 0.72, 0.78, 1)
BLUE = (0.018, 0.28, 0.51, 1)
COPPER = (0.95, 0.18, 0.035, 1)


def material(name, color, metallic, roughness):
    mat = bpy.data.materials.new(name)
    shader = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    shader.inputs["Base Color"].default_value = (*color, 1)
    shader.inputs["Metallic"].default_value = metallic
    shader.inputs["Roughness"].default_value = roughness
    mat.use_backface_culling = True
    return mat


def part(name, mat, vertices, faces):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(vertices, [], faces)
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    assert all(e.is_manifold for e in bm.edges)
    bm.to_mesh(mesh)
    bm.free()
    mesh.materials.append(mat)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    return obj


def spring(name, length, mat):
    # Local +Y is the stretch axis. Move the wire centreline along it, leaving
    # each radial section unchanged. Close the end turns against the seats.
    turns, samples, sides = 6, 40, 8
    wire, radius = 1.25, 11.85
    count = turns * samples

    def points(span):
        end_pitch = 2.65
        assert span - 2 * wire > turns * end_pitch
        for i in range(count + 1):
            t = i / samples
            angle = tau * t
            # The middle four turns take the extra length. A smooth ramp
            # over half a turn on either side avoids a kink in the wire.
            u = min(t, turns - t)
            active = max(0.0, u - 0.75)
            ramp = active**2 if active < 0.5 else active - 0.25
            fraction = ramp / (turns - 2)
            if t > turns / 2:
                fraction = 1 - fraction
            y = wire + t * end_pitch + (span - 2 * wire - turns * end_pitch) * fraction
            for j in range(sides):
                a = tau * j / sides
                r = radius + wire * cos(a)
                yield (0.001 * r * cos(angle), 0.001 * (y + wire * sin(a)), 0.001 * r * sin(angle))

    faces = [list(range(sides)), list(range(count * sides, (count + 1) * sides))]
    for i in range(count):
        for j in range(sides):
            a = i * sides + j
            b = i * sides + (j + 1) % sides
            faces.append((a, b, b + sides, a + sides))
    obj = part(name, mat, list(points(length)), faces)
    for polygon in obj.data.polygons:
        polygon.use_smooth = len(polygon.vertices) == 4
    obj.shape_key_add(name="Basis")
    for label, ratio in [("Bump", 0.6), ("Droop", 1.4)]:
        shape = obj.shape_key_add(name=label, from_mix=False)
        for v, point in zip(shape.data, points(length * ratio), strict=True):
            v.co = point


class Fitting:
    """Closed revolved sections with vertex colours for a single draw surface."""

    def __init__(self):
        self.vertices = []
        self.colors = []
        self.faces = []

    def turn(self, color, profile, steps=24, flute=0.0):
        start = len(self.vertices)
        for j, (z, radius) in enumerate(profile):
            for i in range(steps):
                angle = tau * i / steps
                r = radius - (flute if i % 2 and radius >= 14.5 else 0.0)
                self.vertices.append((r * cos(angle) / 1000, r * sin(angle) / 1000, z / 1000))
                self.colors.append(color)
                a = start + j * steps
                b = start + (j + 1) % len(profile) * steps
                k = (i + 1) % steps
                self.faces.append((a + i, a + k, b + k, b + i))

    def finish(self, name, mat, along_y=False):
        vertices = [(x, z, -y) for x, y, z in self.vertices] if along_y else self.vertices
        mesh = part(name, mat, vertices, self.faces).data
        colors = mesh.color_attributes.new(name="Finish", type="BYTE_COLOR", domain="POINT")
        for dst, color in zip(colors.data, self.colors, strict=True):
            dst.color = color


def hardware(mat):
    # Body local +Z starts at the chassis eye. Keep the 32 mm spring seat
    # and the original seal face free. The flutes wrap the existing nut.
    body = Fitting()
    body.turn(GRAPHITE, [(4, 11.5), (4, 11.9), (5.1, 12.45), (10.7, 12.45), (11.7, 11.9), (11.7, 11.5)])
    body.turn(BLUE, [(6, 12.3), (6, 12.65), (7.6, 12.65), (7.6, 12.3)])
    body.turn(TURNED, [(9, 12.3), (9, 12.6), (9.5, 12.6), (9.5, 12.3)])
    body.turn(BLUE, [(27.9, 13.8), (27.9, 14.3), (28.5, 15.1), (31.3, 15.1),
                     (31.9, 14.3), (31.9, 13.8)], 48, 0.8)
    body.turn(TURNED, [(26.6, 10.3), (26.6, 12), (27.4, 13.1), (28, 13.1), (28, 10.3)])
    body.finish("Preload", mat)

    # The shaft moves relative to the barrel. Seat face at 28 mm, opposite
    # the bump stop. Inside edge of the retaining lip clears the 26.2 mm coil.
    cup = Fitting()
    cup.turn(GRAPHITE, [(13.55, 4.6), (13.55, 5.4), (19, 7.6), (23.6, 12.7), (24.4, 13.7),
                        (28.5, 13.7), (28.5, 13.35), (27.7, 13.35), (27.7, 12),
                        (24, 12), (20, 6.9), (14, 4.6)])
    cup.turn(TURNED, [(24.6, 13.5), (24.6, 13.9), (25.2, 13.9), (25.2, 13.5)])
    cup.turn(BLUE, [(26.1, 13.5), (26.1, 13.95), (27.4, 13.95), (27.4, 13.5)])
    cup.finish("Retainer", mat)

    # The pushrod is 94.431 mm between eyes on both axles. Leave the wrench
    # flats (centre at 74% of the length) and both ball sockets exposed.
    rod = Fitting()
    for start, end in [(16.45, 63.5), (76.3, 77.98)]:
        rod.turn(BLUE, [(start, 2.3), (start, 2.6), (start + 0.6, 2.82),
                        (end - 0.6, 2.82), (end, 2.6), (end, 2.3)], 16)
    for z in (17.4, 60.5):
        rod.turn(COPPER, [(z, 2.74), (z, 3.05), (z + 1.6, 3.05), (z + 1.6, 2.74)], 16)
    rod.finish("Pushrod", mat, along_y=True)


def build():
    if not bpy.app.background:
        raise RuntimeError("Run Blender in background mode")
    bpy.ops.wm.read_factory_settings(use_empty=True)
    steel = material("Resorte_Azul", (0.012, 0.05, 0.55), 1.0, 0.25)
    spring("FrontCoil", 35.5, steel)
    spring("RearCoil", 33.0, steel)
    alloy = material("NitroMachined", (1, 1, 1), 0.54, 0.31)
    hardware(alloy)
    with tempfile.TemporaryDirectory() as scratch:
        path = Path(scratch) / TARGET.name
        bpy.ops.export_scene.gltf(
            filepath=str(path), export_format="GLB", export_apply=True, export_animations=False,
            export_vertex_color="ACTIVE", export_morph=True,
        )
        payload = path.read_bytes()
        if "--check" in sys.argv:
            if TARGET.read_bytes() != payload:
                raise RuntimeError("Stale nitro suspension")
        else:
            TARGET.write_bytes(payload)
    print("Nitro suspension", len(payload), "bytes")


if __name__ == "__main__":
    build()
