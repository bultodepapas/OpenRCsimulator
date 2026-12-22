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
        shape.value = 0.0
        for v, point in zip(shape.data, points(length * ratio), strict=True):
            v.co = point


class Fitting:
    """Closed revolved sections with vertex colours for a single draw surface."""

    def __init__(self):
        self.vertices = []
        self.colors = []
        self.faces = []

    def turn(self, color, profile, steps=24, flute=0.0, center=(0, 0)):
        start = len(self.vertices)
        for j, (z, radius) in enumerate(profile):
            for i in range(steps):
                angle = tau * i / steps
                r = radius - (flute if i % 2 and radius >= 14.5 else 0.0)
                self.vertices.append(((center[0] + r * cos(angle)) / 1000,
                                      (center[1] + r * sin(angle)) / 1000, z / 1000))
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


def drive_boot():
    """Ribbed elastomer around the differential cup. Local +Y follows the axle."""
    # The dogbone's inboard ball is 3.5 mm behind the mouth of the cup.
    # Each fold takes part of the bend. The last land sits on the 8 mm shaft.
    folds = [
        (-5.5, 9.0), (-5.5, 9.65), (-4.9, 10.05), (-4.4, 10.05),
        (-4.1, 9.75), (-1.6, 9.75), (-1.3, 10.05), (0.8, 10.05),
        (2.3, 8.25), (3.8, 9.85), (4.6, 9.85), (6.1, 7.3),
        (7.4, 8.35), (8.2, 8.35), (9.7, 6.15), (11, 7.05),
        (11.8, 7.05), (13.6, 5.2), (16.8, 5.2), (17.1, 4.8),
        (17.1, 3.98), (13.3, 3.98), (11.8, 5.05), (9.6, 5.78),
        (5.8, 6.5), (2, 7.65), (0, 9.0),
    ]
    sides = 24

    def points(angle):
        for y, radius in folds:
            tilt = angle * min(1.0, max(0.0, (y - 1.0) / 12.0))
            for i in range(sides):
                a = tau * i / sides
                x = radius * cos(a)
                yield ((x * cos(tilt) + (y + 3.5) * sin(tilt)) / 1000,
                       ((y + 3.5) * cos(tilt) - x * sin(tilt) - 3.5) / 1000,
                       radius * sin(a) / 1000)

    faces = []
    for j in range(len(folds)):
        a = j * sides
        b = (j + 1) % len(folds) * sides
        for i in range(sides):
            k = (i + 1) % sides
            faces.append((a + i, a + k, b + k, b + i))
    rubber = material("NitroBoot", (0.022, 0.028, 0.034), 0.02, 0.49)
    obj = part("DriveBoot", rubber, list(points(0)), faces)
    for poly in obj.data.polygons:
        poly.use_smooth = True
    obj.shape_key_add(name="Basis")
    bend = obj.shape_key_add(name="Bend", from_mix=False)
    bend.value = 0.0
    for v, point in zip(bend.data, points(tau / 15), strict=True):
        v.co = point


def steering_link(mat):
    # The stock rod is 109.915 mm between balls. The middle 8 mm are
    # already hexagonal. Leave both flats and the ball sockets clear.
    tie = Fitting()
    for sign in (-1, 1):
        for distance in (7.2, 37.7):
            z = 54.9575 + sign * distance
            tie.turn(TURNED, [(z - 1.6, 2.08), (z - 1.6, 3.05), (z - 1.15, 3.6),
                              (z + 1.15, 3.6), (z + 1.6, 3.05), (z + 1.6, 2.08)], 6)
        z = 54.9575 + sign * 22.5
        tie.turn(BLUE, [(z - 12, 2.1), (z - 12, 2.45), (z - 11.4, 2.8),
                        (z + 11.4, 2.8), (z + 12, 2.45), (z + 12, 2.1)], 12)
    # A pair of bands identifies the inboard end.
    for z in (22, 24.2):
        tie.turn(COPPER, [(z, 2.6), (z, 2.98), (z + 1, 2.98), (z + 1, 2.6)], 12)
    tie.finish("TieSleeve", mat, along_y=True)


def beadlock():
    # The original 39.8 mm face falls inside the sidewall at the screw circle.
    # Seat the inner land on the barrel and relieve the back along the bead.
    ring = Fitting()
    white = (1, 1, 1, 1)
    ring.turn(white, [(34, 54.8), (34, 57.15), (37.2, 57.15), (39.5, 58.45),
                      (41.2, 62), (42.1, 64.5), (42.65, 64.5), (43.45, 63.6),
                      (43.45, 56), (42.4, 54.8)], 72)
    ring.finish("ClampRing", material("Aluminio_Anodizado", (0.85, 0.58, 0.16), 1, 0.24), along_y=True)
    heads, sockets = Fitting(), Fitting()
    for i in range(12):
        a = tau * (i + 0.5) / 12
        center = (59.8 * cos(a), 59.8 * sin(a))
        heads.turn(white, [(43.41, 0.92), (43.41, 1.94), (43.76, 1.94),
                           (44.52, 1.32), (44.52, 0.92)], 12, center=center)
        sockets.turn(white, [(43.43, 0.1), (43.43, 0.99), (44.32, 0.99), (44.32, 0.1)],
                     6, center=center)
    heads.finish("ClampHeads", material("Acero_Oscuro", (0.09, 0.09, 0.10), 1, 0.30), along_y=True)
    sockets.finish("ClampSockets", material("Plastico_Negro", (0.022, 0.022, 0.024), 0, 0.45), along_y=True)


def wheel_face(mat):
    face = Fitting()

    def pad(color, angle, radius, shape, y, height):
        # Fitting.finish rotates the local spindle onto +Y. Positive angle
        # runs counterclockwise from +X towards +Z in the owner's rim sketch.
        start = len(face.vertices)
        for depth in (y, y + height):
            for u, v in shape:
                x = (radius + u) * cos(angle) - v * sin(angle)
                z = (radius + u) * sin(angle) + v * cos(angle)
                face.vertices.append((x / 1000, -z / 1000, depth / 1000))
                face.colors.append(color)
        count = len(shape)
        for offset in (start, start + count):
            face.faces.append(tuple(range(offset, offset + count)))
        for i in range(count):
            a = start + i
            b = start + (i + 1) % count
            face.faces.append((a, b, b + count, a + count))

    # A stepped centre ring leaves the single hex fastener accessible.
    face.turn(GRAPHITE, [(34.95, 10.1), (34.95, 19.45), (35.6, 19.45),
                         (36.6, 18.55), (36.6, 10.8), (36.1, 10.1)], 48)
    face.turn(BLUE, [(36.5, 10.9), (36.5, 12.8), (37.35, 12.3), (37.35, 10.9)], 36)
    face.turn(TURNED, [(36.5, 17.8), (36.5, 18.4), (36.85, 18.25), (36.85, 17.8)], 48)
    # Six recessed spoke inserts follow the original 17.5 x 5 mm pockets.
    pocket = [(s * (6.25 + 2.12 * cos(a)), s * 2.12 * sin(a))
              for s in (1, -1) for a in [tau * (i / 12 - 0.25) for i in range(7)]]
    for i in range(6):
        a = tau * i / 6
        pad(GRAPHITE, a + tau * 0.01375, 37, pocket, 31.46, 0.39)
        pad(TURNED, a, 15.3, [(1.72 * cos(j * tau / 6), 1.72 * sin(j * tau / 6)) for j in range(6)],
            36.55, 0.47)
        pad(GRAPHITE, a, 15.3, [(0.85 * cos(j * tau / 6), 0.85 * sin(j * tau / 6)) for j in range(6)],
            37.0, 0.11)

    # Two turned lands flank the 12 original beadlock fasteners on a 119.6 mm PCD.
    for r in (56.65, 62.9):
        face.turn(TURNED, [(43.4, r - 0.44), (43.4, r + 0.44), (43.72, r + 0.22),
                           (43.72, r - 0.22)], 72)
    for i in range(12):
        a = tau * i / 12
        # Three slanted index marks between each pair of bolt heads.
        for j in (-1, 0, 1):
            pad(TURNED if i % 3 == 0 else GRAPHITE, a + j * 0.056, 59.8,
                [(-1.95, -1.9), (1.95, -0.25), (1.95, 1.9), (-1.95, 0.25)], 43.4, 0.29)
    face.finish("WheelFace", mat, along_y=True)


def build():
    if not bpy.app.background:
        raise RuntimeError("Run Blender in background mode")
    bpy.ops.wm.read_factory_settings(use_empty=True)
    steel = material("Resorte_Azul", (0.012, 0.05, 0.55), 1.0, 0.25)
    spring("FrontCoil", 35.5, steel)
    spring("RearCoil", 33.0, steel)
    alloy = material("NitroMachined", (1, 1, 1), 0.54, 0.31)
    hardware(alloy)
    drive_boot()
    steering_link(alloy)
    beadlock()
    wheel_face(alloy)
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
