"""Build the original Heron 110 blockout from FRD measurements in metres."""
from ast import literal_eval
from math import atan2, cos, radians, sin, tau
from pathlib import Path
import argparse
import json
import re
import sys

import bmesh
import bpy
from mathutils import Vector

ROOT = Path(__file__).resolve().parents[3]
TABLE = ROOT / "app/aircraft/heron_110_geometry.gd"
OUTPUT = ROOT / "app/assets/aircraft/heron-110/heron_110.glb"
PROPELLER_PITCH = 0.2032  # 8 in, the G30 and N120 propellers
IVORY, TEAL, ORANGE, GLASS, ALLOY, RUBBER = range(6)


def read_geometry():
    variables = dict(re.findall(r"^const (\w+) := (.*?)(?=\n(?:const |##|$))",
                                TABLE.read_text(), re.MULTILINE | re.DOTALL))
    return {key: literal_eval(value) for key, value in variables.items()}


def paint(name, rgb, metallic=0.0, roughness=0.35):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    shader = mat.node_tree.nodes["Principled BSDF"]
    color = tuple((c / 255.0) ** 2.2 for c in bytes.fromhex(rgb)) + (1.0,)
    shader.inputs["Base Color"].default_value = color
    shader.inputs["Metallic"].default_value = metallic
    shader.inputs["Roughness"].default_value = roughness
    mat.diffuse_color = color
    return mat


def xyz(p):
    return Vector((p[1], p[0], -p[2]))


class Part:
    """One mesh per pivot or rigid assembly. Rings may use different face colors."""

    def __init__(self, name, section, pivot=(0, 0, 0)):
        self.name, self.section, self.pivot = name, section, xyz(pivot)
        self.verts, self.faces, self.colors = [], [], []

    def loft(self, rows, shade, step=None):
        n = len(rows[0])
        start = len(self.verts)
        for row in rows:
            assert len(row) == n
            self.verts.extend(xyz(p) - self.pivot for p in row)
        for i in range(len(rows) - 1):
            for j in range(n):
                a = start + i * n + j
                b = start + i * n + (j + 1) % n
                if step is not None and j in (1, n - 2):
                    # Split each side at the afterbody chine. At the step itself
                    # the side is collinear, so only the V-bottom needs a face.
                    if i == step:
                        continue
                    if i == step - 1:
                        if j != 1:
                            a, b = b, a
                        self.faces.extend([(a, b, b+n), (a, b+n, a+2*n), (a, a+2*n, a+n)])
                        self.colors.extend([shade(i, j)] * 3)
                        continue
                self.faces.append((a, b, b + n, a + n))
                self.colors.append(shade(i, j) if callable(shade) else shade)
        for i in (0, len(rows) - 1):
            self.faces.append([start + i * n + j for j in range(n)])
            self.colors.append(shade(max(0, i-1), 0) if callable(shade) else shade)

    def tube(self, a, b, radius, color=ALLOY, count=8):
        axis = (Vector(b) - Vector(a)).normalized()
        u = axis.orthogonal().normalized() * radius
        v = axis.cross(u)
        self.loft([[Vector(p) + u * cos(tau*j/count) + v * sin(tau*j/count)
                    for j in range(count)] for p in (a, b)], color)

    def finish(self):
        mesh = bpy.data.meshes.new(self.name)
        mesh.from_pydata(self.verts, [], self.faces)
        for m in PALETTE:
            mesh.materials.append(m)
        for face, index in zip(mesh.polygons, self.colors, strict=True):
            face.material_index = index
        bm = bmesh.new()
        bm.from_mesh(mesh)
        # The two sections at each step deliberately share the upper rim.
        if self.name.startswith("float_"):
            bmesh.ops.remove_doubles(bm, verts=list(bm.verts), dist=0.000001)
        bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
        assert all(f.calc_area() > 1e-10 for f in bm.faces), self.name
        assert all(e.is_manifold for e in bm.edges), self.name
        assert bm.calc_volume(signed=True) > 0.0, self.name
        print(f"{self.name}: {bm.calc_volume()*1000:.3f} L")
        bm.to_mesh(mesh)
        bm.free()
        mesh.update()
        obj = bpy.data.objects.new(self.name, mesh)
        obj["openrc_section"] = self.section
        obj.location = self.pivot
        bpy.context.scene.collection.objects.link(obj)


def cabin():
    # Upper cabin shoulder forms a continuous sill. Dark glazing wraps around the windshield.
    hull = Part("cabin", "core")
    rows = []
    for x, w, roof, floor in [
            (.295, .082, .047, .215), (.145, .100, .037, .240),
            (.018, .114, -.004, .250), (-.108, .115, -.006, .253),
            (-.125, .115, -.006, .252), (-.33, .106, .005, .237),
            (-.350, .104, .009, .236), (-.52, .087, .060, .214),
            (-.94, .050, .080, .177), (-1.27, .024, .091, .151),
            (-1.40, .012, .113, .134)]:
        depth = floor - roof
        ring = [(.72, 0), (.9, .07), (1, .43), (1, .49), (.99, .57), (.87, .87), (.55, 1)]
        ring += [(-a, b) for a, b in reversed(ring)]
        rows.append([(x, y*w, roof + d*depth) for y, d in ring])

    def cabin_color(i, j):
        if i == 1 and j in (13, 0, 12):
            return GLASS
        if i in (2, 4, 6) and j in (1, 11):
            return GLASS
        if j in (3, 9):
            return ORANGE
        return TEAL if j in range(4, 9) else IVORY

    hull.loft(rows, cabin_color)
    hull.finish()
    cowl = Part("cowling", "engine")
    cowl.loft([[(x, r*cos(tau*j/24), .13 + r*sin(tau*j/24)) for j in range(24)]
               for x, r in [(.41, .065), (.394, .086), (.376, .090), (.302, .098), (.288, .099)]],
              lambda i, j: [RUBBER, ORANGE, TEAL, IVORY][i])
    cowl.tube((.385, 0, .13), (.435, 0, .13), .017)
    cowl.finish()
    exhaust = Part("exhaust", "engine")
    exhaust.tube((.325, .074, .186), (.255, .088, .250), .012, RUBBER)
    exhaust.finish()
    rotor = Part("propeller", "propeller", (.435, 0, .13))
    rotor.loft([[(x, r*cos(tau*j/16), .13 + r*sin(tau*j/16)) for j in range(16)]
                for x, r in [(.479, .002), (.467, .018), (.445, .028), (.424, .03)]], ORANGE)
    # The lower blade goes left (clockwise seen from behind), so its left edge leads and sits forward by the pitch.
    # Towards the hub the angle stops at 35 degrees, where the spinner hides the root.
    for side in (-1, 1):
        rotor.loft([[(.435 + u*cos(b) - v*sin(b), side*(y + u*sin(b) + v*cos(b)), .13 + side*z)
                     for b in [min(atan2(PROPELLER_PITCH, tau*z), radians(35))]
                     for u, v in [(-.004, -w), (-.004, w), (.004, w), (.004, -w)]]
                    for z, y, w in [(.014, 0, .008), (.073, .008, .016),
                                    (.199, -.003, .011), (.218, -.005, .009), (.2286, -.006, .004)]],
                   lambda i, j: [RUBBER, RUBBER, IVORY, ORANGE][i])
    rotor.finish()


def wing(side, label):
    section = "wing_" + label
    wing = Part(section, section)
    # Cambered half-wing with separate trailing-edge surfaces and rounded orange tips.
    wing.loft([[(-offset - chord*f, side*y, z*chord) for f, z in
                [(0, 0), (.015, -.024), (.05, -.046), (.14, -.068), (.30, -.078),
                 (.55, -.056), (.75, -.030), (.75, .016), (.37, .032), (.13, .027), (.02, .014)]]
               for y, offset, chord in [(0, 0, .368), (.97, 0, .368), (1.01, 0, .368),
                                        (1.05, 0, .368), (1.12, 0, .368), (1.19, 0, .368),
                                        (1.245, .005, .358), (1.3, .025, .318),
                                        (1.347, .068, .232), (1.383, .13, .108), (1.397, .17, .028)]],
              lambda i, j: ORANGE if i in (1, 3) or i >= 6 else TEAL if j >= 6 or j == 0 else IVORY)
    # Fill the center and the curved tip outside the hinged panels.
    def trailing(part, rows, color):
        part.loft([[(-x, side*y, z) for x, z in [(le, -.0105), (te, -.0015), (te, .0015), (le, .0055)]]
                   for y, le, te in rows], color)

    trailing(wing, [(0, .276, .368), (.135, .276, .368)], IVORY)
    trailing(wing, [(1.245, .2735, .363), (1.3, .2635, .343), (1.347, .242, .300),
                    (1.383, .211, .238), (1.397, .191, .198)], ORANGE)
    for x, tip in [(.045, -.065), (-.29, -.245)]:
        wing.tube((x, side*.090, .213), (tip, side*.89, .008), .008, TEAL)
    wing.finish()
    for name, lo, hi in [("flap", .14, .68), ("aileron", .69, 1.24)]:
        surface = Part(name + "_" + label + "_hinge", section, (-.278, side*lo, 0))
        trailing(surface, [(lo, .278, .368), (hi, .278, .363 if name == "aileron" else .368)],
                 lambda i, j: TEAL if j == 2 else IVORY)
        surface.finish()


def tail():
    for name, start, end, size in [("stabilizer", 1.12, 1.313, .48), ("elevator_hinge", 1.315, 1.43, .457)]:
        part = Part(name, "horizontal_tail", (-start, 0, .115))
        # Split the elevator leaves at the tailpost for combined up and yaw travel.
        inner = .088 if name == "elevator_hinge" else .0
        for side in (-1, 1):
            part.loft([[(-x, side*y, .115 + z) for x, z in
                        [(start+cut, -.007), (end, -.005), (end, .005), (start+cut, .007)]]
                       for y, cut in [(inner, 0), (size-.11, 0), (size-.062, .005), (size, .056)]],
                      lambda i, j: ORANGE if i == 2 else TEAL if j == 2 else IVORY)
        part.finish()
    for name, profile in [
            ("fin", [(.099, .948, 1.323), (.02, 1.06, 1.323), (-.17, 1.185, 1.323), (-.214, 1.226, 1.323), (-.25, 1.30, 1.323)]),
            ("rudder_hinge", [(.098, 1.325, 1.445), (.02, 1.325, 1.445), (-.17, 1.325, 1.425), (-.214, 1.325, 1.395), (-.25, 1.325, 1.347)])]:
        part = Part(name, "vertical_tail", (-1.325, 0, .099))
        part.loft([[(-x, y, z) for x, y in [(le, -.009), (te, -.006), (te, .006), (le, .009)]]
                   for z, le, te in profile], lambda i, j: [TEAL, IVORY, TEAL, ORANGE][i])
        part.finish()


def floats():
    table = read_geometry()
    half = table["FLOAT_TRACK"] / 2
    deck = table["FLOAT_DECK"]
    rig = Part("bracing", "gear")
    for x in (.12, -.355):
        rig.tube((x, -half, deck-.007), (x, half, deck-.007), .009, TEAL)
    for side, label in [(-1, "left"), (1, "right")]:
        y = side * half
        part = Part("float_" + label, "gear")
        rows = []
        for x, w, keel in table["FLOAT_SECTIONS"]:
            chine = keel - w * table["CHINE_RISE_PER_HALF_BEAM"]
            profile = [(0, keel), (w, chine), (w, deck+.022*w/.056),
                       (.98*w, deck+.014*w/.056), (.85*w, deck)]
            profile += [(-a, z) for a, z in reversed(profile[1:])]
            rows.append([(x, y + a, z) for a, z in profile])
        step, = [i for i in range(len(rows)-1) if rows[i][0][0] == rows[i+1][0][0]]
        part.loft(rows, lambda i, j: ORANGE if i <= 1 or j in (2, 6)
                  else TEAL if j in (0, 1, 7, 8) else IVORY, step)
        part.finish()
        for x, upper in [(.12, .083), (-.355, -.282)]:
            rig.tube((upper, side*.067, .209), (x, y, deck), .011)
            rig.tube((upper, -side*.067, .209), (x, y, deck), .0022, RUBBER)
            rig.tube((x-.03, y, deck), (x+.03, y, deck), .012, TEAL)
        rig.tube((.12, y, deck), (-.282, side*.067, .209), .0025, RUBBER)
        rig.tube((-.355, y, deck), (.083, side*.067, .209), .0025, RUBBER)
        pivot = (-.867, y, deck)
        blade = Part("water_rudder_" + label + "_hinge", "gear", pivot)
        blade.tube((-.867, y, deck-.017), (-.867, y, .48), .004)
        blade.loft([[(-x, y + dy, z) for x, dy in [(le, -.002), (te, -.002), (te, .002), (le, .002)]]
                    for z, le, te in [(.453, .865, .923), (.53, .866, .954), (.56, .89, .948)]],
                   TEAL)
        blade.finish()
    rig.finish()


def paint_layout(obj):
    """Project in assembled rest space so the film crosses each hinge in register.

    Coordinates are pixels from the top left of the 2048 x 1024 stock sheet.
    Port and starboard intentionally share the unlettered hull, fin and floats.
    """
    mesh = obj.data
    layer = mesh.uv_layers.new(name="Stock")
    name = obj.name
    for face in mesh.polygons:
        up = face.normal.z >= 0
        center = face.center + obj.location
        for i in face.loop_indices:
            side, forward, height = mesh.vertices[mesh.loops[i].vertex_index].co + obj.location
            aft, down = -forward, -height
            if name.startswith(("wing_", "aileron_", "flap_")) and center.z > -.05:
                u, v = 1024 + side * 700, (16 if up else 304) + aft * 700
            elif name == "cabin":
                u, v = 32 + (.30 + aft) * 620, 596 + down * 605
            elif name.startswith("float_"):
                u, v = 30 + (.641 + aft) * 430, 775 + (down - .414) * 1060
            elif name in ("fin", "rudder_hinge"):
                u, v = 727 + (aft - .948) * 700, 771 + (down + .25) * 660
            elif name in ("stabilizer", "elevator_hinge"):
                u = 1525 + side * 770
                v = 774 + (aft - 1.12) * 720 if up else 590 + (aft - 1.12) * 491
            else:
                # Solid swatches for fittings, wing stays, cowl and spinner.
                u = 1992 + 25 * side
                v = {IVORY: 800, TEAL: 882, ORANGE: 968}.get(face.material_index, 882) + 20 * down
            assert 0 < u < 2048 and 0 < v < 1024, (name, u, v)
            layer.data[i].uv = (u / 2048, 1 - v / 1024)


def preview_film(image_path):
    """Pack the same opaque stock sheet for an editable Blender inspection copy."""
    image = bpy.data.images.load(str(image_path.resolve()))
    assert tuple(image.size) == (2048, 1024)
    image.pack()
    # Match the in-game stock finish. Unregistered work-in-progress films use plain lacquer.
    registry = json.loads((ROOT / "app/data/vehicle_paints.json").read_text(encoding="utf-8"))
    skins = registry["vehicles"]["heron-110-g30"]["skins"]
    materials = next((s["materials"] for s in skins if s["id"] == image_path.stem), {})
    for slot in (IVORY, TEAL, ORANGE):
        nodes = PALETTE[slot].node_tree
        texture = nodes.nodes.new('ShaderNodeTexImage')
        texture.image = image
        nodes.nodes.active = texture
        texture.location = (-420, 240)
        shader = nodes.nodes.get("Principled BSDF")
        nodes.links.new(texture.outputs["Color"], shader.inputs["Base Color"])
        finish = materials.get(PALETTE[slot].name, {})
        shader.inputs["Roughness"].default_value = finish.get("roughness", .29)
        shader.inputs["Coat Weight"].default_value = finish.get("clearcoat", .22)
        shader.inputs["Coat Roughness"].default_value = finish.get("clearcoat_roughness", .18)
        if "metallic_texture" in finish:
            mask_path = ROOT / "app" / finish["metallic_texture"].removeprefix("res://")
            mask = bpy.data.images.load(str(mask_path), check_existing=True)
            mask.colorspace_settings.name = "Non-Color"
            if not mask.packed_file:
                mask.pack()
            metal = nodes.nodes.new("ShaderNodeTexImage")
            metal.image = mask
            metal.location = (-420, -80)
            nodes.links.new(metal.outputs["Color"], shader.inputs["Metallic"])
            nodes.nodes.active = texture
    # A packed film copy should open on the complete model even offline.
    for area in bpy.context.screen.areas:
        if area.type != "VIEW_3D":
            continue
        view = area.spaces.active
        view.shading.type = "SOLID"
        view.shading.color_type = "TEXTURE"
        view.overlay.show_overlays = False
        view.region_3d.view_location = Vector((0, -.33, -.12))
        view.region_3d.view_distance = 3.5
        view.region_3d.view_rotation = Vector((-.9, 1.6, -1.7)).to_track_quat('-Z', 'Y')


def main():
    global PALETTE
    args = argparse.ArgumentParser()
    args.add_argument("--out", type=Path, default=OUTPUT)
    args.add_argument("--blend", type=Path)
    args.add_argument("--film", type=Path, help="Pack a raster preview into --blend only")
    opts = args.parse_args(sys.argv[sys.argv.index("--")+1:] if "--" in sys.argv else [])
    bpy.ops.wm.read_factory_settings(use_empty=True)
    PALETTE = [paint("Ivory", "fff0cf"), paint("DeepTeal", "085365"),
               paint("RescueOrange", "ff631b"), paint("SmokeBlue", "274761", .35, .14),
               paint("Aluminium", "bfc7cc", .65), paint("Graphite", "232e35")]
    cabin()
    wing(-1, "left")
    wing(1, "right")
    tail()
    floats()
    opts.out.parent.mkdir(parents=True, exist_ok=True)
    for obj in bpy.context.scene.objects:
        paint_layout(obj)
    names = {o.name for o in bpy.context.scene.objects}
    bpy.ops.export_scene.gltf(filepath=str(opts.out.resolve()), export_format="GLB", export_extras=True,
                              export_yup=True, export_apply=True, export_animations=False)
    if opts.blend:
        if opts.film:
            preview_film(opts.film)
        bpy.ops.wm.save_as_mainfile(filepath=str(opts.blend.resolve()))
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(opts.out.resolve()))
    meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    assert {o.name for o in meshes} == names
    assert all(o.data.uv_layers.active is not None for o in meshes)
    assert all(o["openrc_section"] and o.matrix_world.determinant() > 0 for o in meshes)
    bpy.context.view_layer.update()
    assert all(f.area > 1e-10 for o in meshes for f in o.data.polygons)
    points = [o.matrix_world @ v.co for o in meshes for v in o.data.vertices]
    for i, expected in enumerate((2.794, 2.0857, .81)):
        print("dimensions", i, max(p[i] for p in points), min(p[i] for p in points))
        assert abs(max(p[i] for p in points) - min(p[i] for p in points) - expected) < .0001
    print("Heron 110 verified", len(meshes), "meshes", sum(len(o.data.polygons) for o in meshes), "triangles")


if __name__ == "__main__":
    main()

