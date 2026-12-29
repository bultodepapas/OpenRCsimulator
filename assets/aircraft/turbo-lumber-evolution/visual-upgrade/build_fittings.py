"""Build the Lumber's non-paintable parts in Blender. See the aircraft README."""
import argparse
import hashlib
import json
import math
from math import atan2, cos, pi, sin, sqrt, tau
from pathlib import Path
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

HERE = Path(__file__).resolve().parent
REPO = HERE.parents[3]
AIRCRAFT = HERE.parent
OUTPUT = REPO / "app/assets/aircraft/turbo-lumber-evolution/visual-upgrade/fittings.glb"
MANIFEST = json.loads((AIRCRAFT / "source-manifest.json").read_text())
MASTER = MANIFEST["key_files"]["blend"]
PROP = json.loads((AIRCRAFT / "manual.json").read_text())["propeller"]
# Dimensions below are visual estimates in mm in each r2 mesh's local frame.
# Main references are the EFL105250B gallery A30/31, A33, A37, A39, A46 and A47.
MM = 0.001


def finish(name, rgb, roughness, metallic=0.0):
    material = bpy.data.materials.new(name)
    material.diffuse_color = (*rgb, 1.0)
    material.use_backface_culling = True
    shader = material.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Base Color"].default_value = material.diffuse_color
    shader.inputs["Roughness"].default_value = roughness
    shader.inputs["Metallic"].default_value = metallic


class Part:
    """Loft closed sections, preserving material boundaries on a single object."""

    def __init__(self):
        self.points = []
        self.faces = []
        self.slots = []

    def loft(self, rings, material, loop=False):
        n = len(rings[0])
        start = len(self.points)
        for row in rings:
            assert len(row) == n
            self.points.extend(row)
        for i in range(len(rings) if loop else len(rings) - 1):
            a = start + n * i
            b = start + n * ((i + 1) % len(rings))
            for j in range(n):
                k = (j + 1) % n
                self.faces.append((a + j, a + k, b + k, b + j))
                self.slots.append(material)
        if not loop:
            end = start + n * (len(rings) - 1)
            self.faces.extend([tuple(range(start, start + n)), tuple(range(end, end + n))])
            self.slots.extend([material, material])

    def lathe(self, profile, material, segments=40, loop=False):
        angles = [tau * j / segments for j in range(segments)]
        self.loft([[(x, r * cos(a), r * sin(a)) for a in angles]
                   for x, r in profile], material, loop)

    def mesh(self, name):
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata([Vector(point) * MM for point in self.points], [], self.faces)
        slots = list(dict.fromkeys(self.slots))
        for slot in slots:
            mesh.materials.append(bpy.data.materials[slot])
        for poly, slot in zip(mesh.polygons, self.slots, strict=True):
            poly.material_index = slots.index(slot)
            poly.use_smooth = True
        bm = bmesh.new()
        bm.from_mesh(mesh)
        bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
        assert all(e.is_manifold for e in bm.edges) and bm.calc_volume(signed=True) > 0, name
        bmesh.ops.triangulate(bm, faces=list(bm.faces))
        bm.to_mesh(mesh)
        bm.free()
        mesh.set_sharp_from_angle(angle=math.radians(52))
        mesh.update()
        return mesh


def fit_bounds(mesh, reference, axes):
    # The wreck builder takes each local mesh box, including before a wheel
    # spins. Preserve those measured limits, even the small r2 tyre asymmetry.
    for axis in axes:
        old = [v.co[axis] for v in reference.vertices]
        new = [v.co[axis] for v in mesh.vertices]
        low, high = min(old), max(old)
        a, b = min(new), max(new)
        assert max(abs(low - a), abs(high - b)) < 0.003, (mesh.name, axis, low, a, high, b)
        for vertex, x in zip(mesh.vertices, new):
            vertex.co[axis] = low + (x - a) * (high - low) / (b - a)
    mesh.update()


def rotor(old):
    # Local +X points forward. A positive tangent is the leading edge.
    part = Part()
    # Turned ogive, recessed parting line and backing plate. The rotating
    # motor bell stays under the cowl. The three roots enter the spinner.
    part.lathe([(-5.63, 18.9), (-5.32, 19.45), (-3.1, 19.5), (-2.73, 18.94),
                (-2.25, 19.54), (0, 19.6), (5, 19.21), (10, 18.30), (15, 16.90),
                (20, 14.97), (25, 12.64), (30, 9.96), (35, 6.88), (39, 4.04),
                (40.6, 2.52), (41.2, 1.35), (41.372, .42)], "blade")
    part.lathe([(-41.128, 16), (-40, 17.5), (-13, 17.5), (-11, 15.5),
                (-10.6, 5), (-4, 5)], "metal", 28)
    # Radius fraction, chord, thickness ratio and sweep. Twist follows the
    # published pitch. These profiles describe the visible moulding only.
    stations = [
        (.083, 11.0, .47, 0), (.13, 12.7, .36, 0), (.19, 15.6, .23, .4),
        (.27, 18.9, .17, 1.25), (.38, 21.9, .14, 2.65), (.52, 23.8, .118, 4.0),
        (.64, 24.0, .108, 4.6), (.74, 22.9, .099, 4.4), (.83, 20.7, .091, 3.45),
        (.905, 17.9, .088, 1.1), (.956, 15.6, .088, .3)]
    # Retain the four support points of the original rounded tips. Rotate
    # each from its blade into a common radial/tangential frame. Repeating
    # that profile keeps all three blades identical and the shaft centred.
    tips = []
    for axis, extreme, degrees in [(1, max, -50), (2, min, -50), (2, max, 70), (1, min, 190)]:
        _, y, z = extreme(old.vertices, key=lambda v: v.co[axis]).co / MM
        a = math.radians(degrees)
        tips.append((y * cos(a) + z * sin(a), z * cos(a) - y * sin(a)))
    for first, last in [(tips[0], tips[1]), (tips[2], tips[3])]:
        r, t = first
        r2, t2 = last
        stations.append((r, (t - t2) / cos(atan2(PROP["pitch_m"] / MM, tau * r)), .095, t, r2))
    for blade in range(PROP["blades"]):
        angle = math.radians(70) + tau * blade / PROP["blades"]
        rings = []
        for fraction, chord, thickness, sweep, *tip in stations:
            radius = fraction if tip else PROP["diameter_m"] * fraction / (2 * MM)
            twist = atan2(PROP["pitch_m"] / MM, tau * radius)
            profile = []
            for j in range(20):
                # Closed cambered section with a rounded leading edge and thin trailing edge.
                u = .5 - .5 * cos(tau * j / 20)
                half = 5 * thickness * (.2969 * sqrt(u) - .126 * u - .3516 * u**2
                                        + .2843 * u**3 - .1036 * u**4)
                h = chord * (.105 * u * (1 - u) + (half if j <= 10 else -half))
                t = chord * (.5 - u)
                x = 7.1 + t * sin(twist) + h * cos(twist)
                tangential = sweep + t * cos(twist) - h * sin(twist)
                r = radius
                if tip:
                    r += u * (tip[0] - radius)
                    tangential = sweep - u * chord * cos(twist)
                profile.append((x, r * cos(angle) - tangential * sin(angle),
                                r * sin(angle) + tangential * cos(angle)))
            rings.append(profile)
        part.loft(rings, "blade")
    mesh = part.mesh("LumberRotor")
    fit_bounds(mesh, old, (0,))
    return mesh


def wheel(old):
    part = Part()
    # Smooth, slightly flattened shoulder with a mould seam, no hard tread.
    side = [(3.5, 57.99), (8, 57.47), (12, 56.22), (15.6, 54.04), (18.4, 50.98),
            (20.55, 46.82), (21.72, 42), (22, 37.5), (21.53, 32.4), (20.51, 28.6),
            (18.7, 24.9), (16.25, 21.7), (13.9, 19.6), (12.85, 18.45), (11.3, 17.6)]
    part.lathe([(-x, r) for x, r in reversed(side)] + [(0, 58)] + side, "foam", 44, True)
    # Dish and raised rim. Hub screws seat on the recessed 12.4 mm land.
    rim = [(15.3, 2.15), (15.3, 4.9), (14.8, 5.5), (12.4, 6.4),
           (12.4, 12.2), (13.1, 13.35), (14.0, 14), (14.0, 16.65),
           (13.6, 17.35), (12.5, 18.1), (7, 18.1)]
    part.lathe(rim + [(-x, r) for x, r in reversed(rim)], "light_grey", 24, True)
    part.lathe([(15, 1.5), (15, 3.5), (18.6, 3.5), (19.16, 3), (19.16, 1.5)],
               "metal", 6, True)
    if abs(min(v.co.x for v in old.vertices)) < max(v.co.x for v in old.vertices):
        part.points = [(-x, y, z) for x, y, z in part.points]
    mesh = part.mesh("LumberTundra")
    fit_bounds(mesh, old, (0, 1, 2))
    return mesh


def tailwheel(old):
    # The r2 axle runs through local X. The wheel turns around the wire
    # through a 2 mm bore. Keep the original tread and hub envelope.
    part = Part()
    tyre = [(0, 14), (1.6, 13.9), (2.8, 13.44), (3.55, 12.5),
            (3.78, 11.25), (3.52, 9.94), (2.86, 9.1), (2.2, 8.8)]
    part.lathe([(-x, r) for x, r in reversed(tyre[1:])] + tyre, "foam", 32, True)
    hub = [(4.05, 1), (4.05, 2.16), (3.75, 2.51), (1.05, 2.93), (.83, 7.5),
           (3.03, 7.92), (3.21, 8.2), (3.16, 8.78), (2.74, 9.18)]
    part.lathe(hub + [(-x, r) for x, r in reversed(hub)], "nylon", 24, True)
    for side in (-1, 1):
        for spoke in range(10):
            a = tau * spoke / 10
            part.loft([[(side * x, r * cos(a) - t * sin(a), r * sin(a) + t * cos(a))
                        for x, t in [(.72, -.42), (h, -.22), (h, .22), (.72, .42)]]
                       for r, h in [(2.44, 3.14), (8.15, 2.66)]], "nylon")
    mesh = part.mesh("LumberTailwheel")
    fit_bounds(mesh, old, (0, 1, 2))
    return mesh


def tail_wire(old):
    # Fork frame in mm: X up, Y port and Z aft. The steering arm above
    # the bearing follows the original rudder horn. The coil moves the
    # trailing leg to port so only the transverse pin enters the wheel.
    part = Part()
    axle_x, axle_z = -27.908, 21
    radius, height = 3.22, -.4
    dx, dz = height - axle_x, axle_z - radius
    exit_angle = atan2(dz, dx) + math.asin(radius / math.hypot(dx, dz))
    path = [(28.39, 0, 11.85), (20.91, 0, .92), (20.24, 0, .23),
            (19.4, 0, 0), (4, 0, 0)]
    for i in range(51):
        a = (3 * tau + exit_angle) * i / 50
        path.append((height - radius * sin(a), 5.1 * i / 50, radius * (1 - cos(a))))
    # A quarter bend turns the trailing leg onto the axle.
    for i in range(6):
        a = (pi / 2) * i / 5
        offset = 1.2 * (1 - sin(a))
        path.append((axle_x + offset * cos(exit_angle), 3.9 + 1.2 * cos(a),
                     axle_z - offset * sin(exit_angle)))
    path.append((axle_x, -5.8, axle_z))
    points = [Vector(p) for p in path]
    sections = []
    normal = Vector((0, 1, 0))
    for i, point in enumerate(points):
        # Parallel transport keeps the circular sections aligned at bends.
        before = point - points[max(0, i - 1)]
        after = points[min(len(points) - 1, i + 1)] - point
        tangent = (after.normalized() + before.normalized()).normalized()
        normal = (normal - tangent * tangent.dot(normal)).normalized()
        across = tangent.cross(normal)
        sections.append([point + .72 * (normal * cos(a) + across * sin(a))
                         for a in (j * tau / 8 for j in range(8))])
    part.loft(sections, "spring_steel")
    part.lathe([(3.6, .9), (4.1, 1.1), (9, 1.1)], "spring_steel", 12)
    # Retainers are part of the axle, independent of the rolling hub.
    for side in (-1, 1):
        part.loft([[(axle_x + r * cos(a), side * y, axle_z + r * sin(a))
                    for a in (tau * j / 12 for j in range(12))]
                   for y, r in [(4.18, 1.1), (5.65, 1.1), (6, .82)]], "spring_steel")
    mesh = part.mesh("LumberTailWire")
    fit_bounds(mesh, old, (0, 1, 2))
    return mesh


def check_tail_clearance(hosts, parts):
    # Check the complete fork against the rolling tyre and hub. A steering
    # transform is common to both meshes and cancels in this comparison.
    def tree(name, rotation):
        matrix = hosts[name].matrix_world @ rotation
        mesh = parts[name].data
        return BVHTree.FromPolygons([matrix @ v.co for v in mesh.vertices],
                                    [tuple(p.vertices) for p in mesh.polygons], all_triangles=True)

    fork = tree("tailwheel_fork", Matrix.Identity(4))
    for degrees in range(0, 360, 5):
        wheel = tree("tailwheel", Matrix.Rotation(math.radians(degrees), 4, 'X'))
        assert not fork.overlap(wheel), f"Tail wire crosses wheel at {degrees} degrees"


def canopy(old):
    # Rounded wraparound windscreen following the r2 cross sections. The
    # central sill rests on the cowl and the upper corners meet the saddle.
    part = Part()
    fuselage = bpy.data.objects["fuselage_core"]
    screen = []
    for row, center_y in enumerate((60, 47, 40, 34, 28, 22, 16, 10, 4, -2, -7.2)):
        u = row / 10
        front, back = [], []
        for j in range(-16, 17):
            angle = j * pi / 32
            t = abs(sin(angle))
            x = (60.9 - 5.8 * u**2.4) * sin(angle)
            y = center_y - (center_y + 11) * t**6
            z = 23.6 + 65.7 * u - (22 + 4.3 * u) * t**4
            guide = Vector((x, y, z))
            direction = Vector((sin(angle), cos(angle), .78 * cos(angle))).normalized()
            hit, p, _, _ = fuselage.ray_cast((guide + direction * 18) * MM, -direction)
            assert hit and (p / MM - guide).length < 15, (row, j, p)
            skin = p / MM + 1.9 * direction
            # Clear the square foam saddle where the screen turns under
            # the wing. Preserve the flatter upper edge in the centre.
            if row >= 8 and abs(j) >= 9:
                skin.x = math.copysign(max(abs(skin.x), 53.9 if abs(j) >= 10 else 50.6), x)
                skin.y += (row - 7) * .7 * max(0, 1 - abs(abs(j) - 10) / 3)
            skin.y = min(skin.y, 60)
            skin.z = min(skin.z, 89.295)
            front.append(skin)
            back.append(skin - 4 * direction)
        screen.append(front + back[::-1])
    part.loft(screen, "glass")

    # Inset corners and a leaning rear pillar leave the white foam visible as
    # a frame. The top edge sits below the wing saddle, clear of the flaps.
    for sign in (-1, 1):
        for fwd, aft, slope, sill in [(17, 76, 0, -2), (85, 157, 10, -2),
                                      (165, 245.725, 25, 33)]:
            rows = []
            for u, inset in [(0, 4), (.025, 1.1), (.065, 0), (.25, 0), (.5, 0),
                             (.73, 0), (.93, 0), (.975, 1.1), (1, 4)]:
                z = sill + (62 - sill) * u
                y0, y1 = -fwd - inset - (3 if fwd == 165 else 0) * u, -aft + inset + slope * (1 - u)
                outside, inside = [], []
                for k in range(7):
                    y = y0 + (y1 - y0) * k / 6
                    x = 61.25 - 5.9 * (z / 62)**2.85 if z > 0 else 61.25
                    x -= max(-y - 125, 0) * .022
                    if fwd == 165:
                        x = 61.9 - z * .095 - (-y - 165) * .035
                    outside.append((sign * x, y, z))
                    inside.append((sign * (x - 6), y, z))
                rows.append(outside + inside[::-1])
            part.loft(rows, "glass")
    mesh = part.mesh("LumberWindows")
    fit_bounds(mesh, old, (0, 1, 2))
    return mesh


def cowling(old):
    part = Part()
    for sign in (-1, 1):
        # The exhaust is cut on the bias. Roll the wall back into a shallow
        # socket rather than terminating a shiny tube on a flat face.
        def section(y, x, radius, rake=0):
            return [(sign * (x + radius * cos(a)), y + rake * radius * cos(a),
                     -9 + radius * .88 * sin(a)) for a in (tau * j / 24 for j in range(24))]

        pipe = [(190, 50.3, 3.7, 0), (187, 52.7, 6.8, 0), (182, 54.7, 8.1, 0),
                (170, 57.4, 8.15, 0), (148, 60.7, 8.3, .22), (140.3, 61.4, 8.3, .74),
                (140.03, 61.4, 8.06, .74), (140.1, 61.4, 7.65, .74),
                (140.6, 61.4, 7.32, .74), (146.3, 60.6, 7.14, .52), (154, 59.3, 6.9, .2)]
        part.loft([section(*s) for s in pipe], "metal")
        part.loft([section(145.7, 60.8, 7.45, .52), section(147, 60.5, 7.54, .52)], "inlet")
        divider = []
        for dz in [-.39, .39]:
            divider.append([(sign * (61.4 + d), 141.6 + .74 * d + t, -9 + dz)
                            for d, t in [(-7.7, 0), (7.7, 0), (7.7, 7), (-7.7, 7)]])
        part.loft(divider, "metal")
        # A recessed fastener behind the wall of the foam cowl.
        part.loft([[(sign * x, 185 + r * cos(tau * j / 12), .5 + r * sin(tau * j / 12))
                    for j in range(12)] for x, r in [(46, 2), (52.3, 2), (52.8, 1.45)]], "metal")
    # Seat the motor on the firewall, centred on the tilted r2 shaft.
    rotor_frame = bpy.data.objects["propeller_spin"].matrix_world
    # The original bell begins at local -41.13 mm, just forward of the firewall.
    part.loft([[(rotor_frame @ (Vector((x, r * cos(a), r * sin(a))) * MM)) / MM
                for a in (tau * j / 18 for j in range(18))]
               for x, r in [(-49, 8), (-45, 8), (-44, 6), (-40.8, 6)]], "metal")
    # Shade the back of the cooling passages, including the chin scoop.
    # The fixed circular recess sits just behind the rotating backplate.
    part.loft([[(r * cos(a), y, r * sin(a)) for a in (tau * j / 44 for j in range(44))]
               for y, r in [(225, 24), (233.3, 24), (233.3, 18.9), (225, 18.9)]], "inlet", True)
    part.loft([[(x, y, z) for x, z in [(-24, -32), (24, -32), (24, 19), (-24, 19)]]
               for y in (193, 198)], "inlet")
    part.loft([[(x, y, z) for x, z in [(-16.5, -42), (16.5, -42), (16.5, -34), (-16.5, -34)]]
               for y in (193, 196.2)], "inlet")
    mesh = part.mesh("LumberExhaust")
    # Match only the metal envelope, not the entire cowl.
    old_metal = [old.vertices[i].co for p in old.polygons if old.materials[p.material_index].name == "metal"
                 for i in p.vertices]
    scale = max(abs(p.x) for p in old_metal) / .0697
    shift = min(p.y for p in old_metal) - min(v.co.y for v in mesh.vertices)
    for v in mesh.vertices:
        v.co.x *= scale
        v.co.y += shift
    return mesh


def wing_retainer(part):
    # A37. The centre fasteners run through the fixed roots into the
    # fuselage. Sample the aft face of each wing to follow the dihedral.
    def seat(x, y, depth):
        wing = bpy.data.objects["wing_left_fixed" if x < 0 else "wing_right_fixed"]
        hit, point, _, _ = wing.ray_cast(Vector((x, y - 188, 200)) * MM, (0, 0, -1))
        assert hit and 0.09 < point.z < 0.105
        return x, y - 188, point.z / MM + depth

    # Constant-width centre with half-round ends and a small rolled edge.
    rings = []
    angles = [math.radians(a) for a in (0, 15, 30, 45, 60, 75, 87)]
    end = [(20 + 9 * sin(a), 9 * cos(a)) for a in angles]
    for x, width in [(-x, w) for x, w in reversed(end)] + [(0, 9)] + end:
        bevel = min(.36, width / 2)
        rings.append([seat(x, y, h) for y, h in [(-width, -.45), (-width, .94),
                      (-width + bevel, 1.25), (width - bevel, 1.25), (width, .94), (width, -.45)]])
    part.loft(rings, "nylon")
    for center in (-20, 20):
        angles = [tau * j / 16 for j in range(16)]
        part.loft([[seat(center + r * cos(a), r * sin(a), h) for a in angles]
                   for r, h in [(4.4, .6), (4.15, 1.65), (3.55, 1.83), (3.12, 1.36), (3.12, .6)]],
                  "nylon", True)
        part.loft([[seat(center + r * cos(a), r * sin(a), h) for a in angles]
                   for r, h in [(1.68, -9), (1.68, .8), (2.95, 1.25), (2.5, 1.67)]], "metal")


def saddles(_old):
    # Fixed seats on the fuselage. Neither the cosmetic retaining pins nor
    # the clevises on the two cable ends follow the articulating legs.
    part = Part()
    for side in (-1, 1):
        profile = [(2, -61), (2, -93), (-1, -94.8), (-8, -94.8), (-12, -85),
                   (-62, -85), (-66, -94.8), (-73, -94.8), (-76, -93), (-76, -61),
                   (-66, -62), (-59, -68), (-17, -68), (-8, -62)]
        # Shallow bevel on the exposed face of the nylon retaining plate.
        part.loft([[(side * x, -37 + (y + 37) * factor, -78 + (z + 78) * factor)
                    for y, z in profile] for x, factor in [(53.35, 1), (54.3, 1), (55.6, .96)]], "nylon")
        for y in (-4, -70):
            for z in (-69, -87):
                part.loft([[(side * x, y + r * cos(tau * j / 12), z + r * sin(tau * j / 12))
                            for j in range(12)] for x, r in [(54, 2.6), (56.2, 2.6), (56.7, 2)]], "metal")
    ends = json.loads((AIRCRAFT / "geometry.json").read_text())["landing_gear"]["suspension"]["cable_endpoints"]
    for cable in ends.values():
        x, z, aft = Vector(cable["fuselage_eyelet"]) / MM
        part.loft([[(x + r * cos(tau * j / 12), -aft + r * sin(tau * j / 12), z + dz)
                    for j in range(12)] for dz, r in [(13, 4.2), (3, 4.2), (2, 3), (-.9, 3), (-2, 2)]], "metal")
    wing_retainer(part)
    return part.mesh("LumberSaddles")


def wing_fittings(old):
    # The six small V mouldings share a slot with both servo covers and
    # underside stripes. Keep the latter in their original finish.
    mesh = old.copy()
    bm = bmesh.new()
    bm.from_mesh(mesh)
    grey = old.materials.find("dark_grey")
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.material_index != grey], context='FACES')
    mesh.materials.clear()
    mesh.materials.append(bpy.data.materials["dark_grey"])
    mesh.materials.append(bpy.data.materials["nylon"])
    # Track components by position across split normals, without welding
    # the export or changing the painted stripes' triangle order.
    at_point = {}
    for face in bm.faces:
        face.material_index = 0
        for v in face.verts:
            at_point.setdefault(tuple(v.co), []).append(face)
    pending = set(bm.faces)
    stays = 0
    while pending:
        island = set()
        stack = [pending.pop()]
        while stack:
            face = stack.pop()
            island.add(face)
            for v in face.verts:
                for other in at_point[tuple(v.co)]:
                    if other in pending:
                        pending.remove(other)
                        stack.append(other)
        if min(v.co.z - abs(v.co.x) * .035 for f in island for v in f.verts) < .06:
            assert len(island) == 128, len(island)
            for face in island:
                face.material_index = 1
            stays += 1
    assert stays == 3
    bm.to_mesh(mesh)
    bm.free()
    mesh.update()
    return mesh


def install(host, fitted):
    """Preview the same slot replacement as the Godot finish layer."""
    if host.name not in ("r2_cowl", "r2_wing_left_fixed", "r2_wing_right_fixed", "r2_fuselage_core"):
        host.data = fitted
        return
    bm = bmesh.new()
    bm.from_mesh(host.data)
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if host.data.materials[f.material_index].name
                              in fitted.materials.keys()], context='FACES')
    bm.to_mesh(host.data)
    bm.free()
    child = bpy.data.objects.new(fitted.name, fitted)
    bpy.context.collection.objects.link(child)
    child.parent = host


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--out", type=Path, default=OUTPUT)
    parser.add_argument("--preview", type=Path, help="Optional scratch .blend of the full airframe")
    args = parser.parse_args(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else [])
    source = REPO / MANIFEST["delivery_root"] / MASTER["path"]
    assert hashlib.sha256(source.read_bytes()).hexdigest() == MASTER["sha256"]
    bpy.ops.wm.open_mainfile(filepath=str(source), use_scripts=False)
    # The blur profiler needs the hub and blades on a common surface.
    finish("blade", (.018, .021, .027), .335, .06)
    finish("inlet", (.017, .019, .022), .84)
    finish("nylon", (.71, .70, .67), .64)
    finish("spring_steel", (.038, .044, .05), .37, .6)
    objects = bpy.data.objects
    parts = {"propeller_rotor": rotor, "canopy_glass": canopy, "cowl": cowling,
             "wheel_left": wheel, "wheel_right": wheel, "fuselage_core": saddles,
             "tailwheel": tailwheel, "tailwheel_fork": tail_wire,
             "wing_left_fixed": wing_fittings, "wing_right_fixed": wing_fittings}
    hosts = {name: objects[name] for name in parts}
    bpy.ops.object.select_all(action='DESELECT')
    for name, build in parts.items():
        host = hosts[name]
        host.name = "r2_" + name
        ob = bpy.data.objects.new(name, build(host.data))
        bpy.context.collection.objects.link(ob)
        ob.select_set(True)
    check_tail_clearance(hosts, objects)
    output = args.out.resolve()
    assert output.suffix == ".glb" and not output.is_relative_to(REPO / "assets/source-deliveries")
    bpy.ops.export_scene.gltf(filepath=str(output), export_format="GLB", use_selection=True,
                              export_yup=True, export_apply=True, export_animations=False)
    print("FITTINGS", hashlib.sha256(output.read_bytes()).hexdigest())
    if args.preview:
        preview = args.preview.resolve()
        assert preview.suffix == ".blend" and not preview.is_relative_to(REPO / "assets/source-deliveries")
        for name, host in hosts.items():
            patch = objects[name]
            install(host, patch.data)
            bpy.data.objects.remove(patch, do_unlink=True)
            host.name = name
        bpy.ops.wm.save_as_mainfile(filepath=str(preview), compress=True)


if __name__ == "__main__":
    main()
