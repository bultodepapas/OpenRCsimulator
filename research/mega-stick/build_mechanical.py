"""MGS-17. Build editable mechanical studies from verified deliveries, never the game packs.

Run with Blender --factory-startup --disable-autoexec -b <master> --python-exit-code 1
-P research/mega-stick/build_mechanical.py -- /path/to/new.blend
"""
import math
from pathlib import Path
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

HERE = Path(__file__).resolve().parent
sys.path[:0] = [str(HERE), str(HERE.parent / "exploration")]
import airframe_additions as timber
import derive_low as D
import mechanical_engine as engine

MM = 1 / (1000 * D.UNIT_M)


def update():
    bpy.context.view_layer.update()


def change_points(obj, transform):
    """Edit in aircraft millimetres. Keep the original pivot, parents and animation."""
    if obj.data.users > 1:
        obj.data = obj.data.copy()
    world = Matrix.Scale(1 / MM, 4) @ obj.matrix_world
    local = world.inverted()
    for vertex in obj.data.vertices:
        point = world @ vertex.co
        transform(point)
        vertex.co = local @ point
    obj.data.update()


def stock(obj, profile, axis, intervals):
    """Mill the step for the 3 mm backer, leaving the two original glue faces."""
    bm = bmesh.new()
    for low, high in intervals:
        ring = []
        for x, normal in profile:
            point = Vector((x, normal, low) if axis == 2 else (x, low, normal))
            ring.append(bm.verts.new(point * MM))
        face = bm.faces.new(ring)
        out = bmesh.ops.extrude_face_region(bm, geom=[face])
        shift = Vector()
        shift[axis] = (high - low) * MM
        bmesh.ops.translate(bm, vec=shift, verts=[v for v in out["geom"] if isinstance(v, bmesh.types.BMVert)])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bm.to_mesh(obj.data)
    bm.free()
    obj.data.update()


FIREWALL = "Mamparo_frontal_sin_perforaciones"
NOSE_DOUBLERS = ("F05_Refuerzo_lateral_morro_Der", "F05_Refuerzo_lateral_morro_Izq")
TRIANGLE_LEG_M = 0.0127  # 1/2 in balsa triangle stock


def add_triangle_stock(scene, root):
    """The masters glue the firewall to the fuselage with nothing behind it; stick kits (RHB Ultra Stick plan:
    'balsa triangle stock 4 sides') fillet that joint with triangle stock. Adds four balsa strips along the
    firewall's rear inner edges, as generated parts. Returns a repair log."""
    firewall = bpy.data.objects.get(FIREWALL)
    doublers = [bpy.data.objects.get(n) for n in NOSE_DOUBLERS]
    if firewall is None or None in doublers or not firewall.visible_get():
        return []

    def box(obj):
        pts = [obj.matrix_world @ Vector(c) for c in obj.bound_box]
        return Vector([min(p[i] for p in pts) for i in range(3)]), Vector([max(p[i] for p in pts) for i in range(3)])
    flo, fhi = box(firewall)
    inner_y = min(min(abs(lo.y), abs(hi.y)) for lo, hi in (box(d) for d in doublers))
    zs = [box(d) for d in doublers]
    z_low, z_high = max(lo.z for lo, _ in zs), min(hi.z for _, hi in zs)
    leg = TRIANGLE_LEG_M / D.UNIT_M
    x0 = fhi.x  # the firewall's rear face (the nose is -X)
    balsa = next((m for m in bpy.data.materials if m.name.startswith("V56 | Lite · Balsa")), None)
    made = []
    # (name, start, end, the two leg directions in the plane across the strip)
    strips = (
        ("Triangulo_cortafuegos_superior", Vector((x0, -inner_y, z_high)), Vector((x0, inner_y, z_high)), Vector((0, 0, -1))),
        ("Triangulo_cortafuegos_inferior", Vector((x0, -inner_y, z_low)), Vector((x0, inner_y, z_low)), Vector((0, 0, 1))),
        ("Triangulo_cortafuegos_Der", Vector((x0, -inner_y, z_low + leg)), Vector((x0, -inner_y, z_high - leg)), Vector((0, 1, 0))),
        ("Triangulo_cortafuegos_Izq", Vector((x0, inner_y, z_low + leg)), Vector((x0, inner_y, z_high - leg)), Vector((0, -1, 0))),
    )
    aft = Vector((1, 0, 0))
    for name, a, b, inward in strips:
        verts = [a, a + aft * leg, a + inward * leg, b, b + aft * leg, b + inward * leg]
        faces = [(0, 1, 2), (3, 5, 4), (0, 3, 4, 1), (1, 4, 5, 2), (2, 5, 3, 0)]
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata([tuple(v) for v in verts], [], faces)
        fix = bmesh.new()
        fix.from_mesh(mesh)
        bmesh.ops.recalc_face_normals(fix, faces=fix.faces)
        fix.to_mesh(mesh)
        fix.free()
        mesh.update()
        if balsa is not None:
            mesh.materials.append(balsa)
        obj = bpy.data.objects.new(name, mesh)
        scene.collection.objects.link(obj)
        obj.parent = root
        made.append(("added", name))
    bpy.context.view_layer.update()
    return made


def firewall():
    # FW1. Existing strips are built in root space by add_triangle_stock.
    plate = bpy.data.objects["V12_Contraplaca_interior_propuesta"]
    low, high = (v / MM for v in timber._box(plate))
    for suffix, axis, sense, gap in (
        ("Der", 2, 1, (253.5, 267)), ("Izq", 2, -1, None),
        ("superior", 1, -1, None), ("inferior", 1, 1, (-35, -20.5)),
    ):
        obj = bpy.data.objects["Triangulo_cortafuegos_" + suffix]
        lo, hi = (v / MM for v in timber._box(obj))
        normal = 3 - axis
        outside = (lo if sense == 1 else hi)[normal]
        step = (low if sense == 1 else high)[normal] - sense * 0.05
        # A small fit allowance at the corner avoids a knife-edge intersection.
        back = high.x + 0.03  # adhesive film
        profile = [(lo.x, outside), (hi.x, outside),
                   (back, outside + sense * (hi.x - back)), (back, step), (lo.x, step)]
        intervals = [(lo[axis], hi[axis])] if gap is None else [(lo[axis], gap[0]), (gap[1], hi[axis])]
        stock(obj, profile, axis, intervals)
    update()


def bolt_labels():
    # FW2. This is the under-head length of the illustrated bolt.
    for i in range(1, 5):
        bolt = bpy.data.objects[f"V12_Perno_M6x80_vastago_{i:02d}"]
        bolt.name = bolt.name.replace("M6x80", "M6x30")


def muffler():
    # EN1/EN3. Leave both tool ports cylindrical. The fitted TIG joint and
    # the port in the chamber share a taper. The discharge lip stays round.
    def shorten(p):
        p.x -= 5 * min(1, max(0, (p.x + 635.5) / (635.5 - 613.013)))

    def transition(p):
        if p.z > 185:
            shorten(p)
        else:
            p.x -= 2

    for obj in bpy.data.objects:
        if obj.name.startswith("V266 · 123MFL | Tubo de descarga"):
            change_points(obj, transition)
        elif obj.name.startswith(("V266 · 123MFL | Cámara", "V266 · 123MFL | Soldadura")):
            change_points(obj, shorten)
    update()


def ignition():
    # EN2. Fit the compressible pad to the flat firewall, retaining its front contour.
    wall = timber._box(bpy.data.objects["Mamparo_frontal_sin_perforaciones"])[0].x / MM

    def seat(p):
        if p.x > wall - 2:
            p.x = wall - 0.02  # adhesive film

    change_points(bpy.data.objects["V267 · CDI · almohadilla al mamparo"], seat)
    update()


def weld_clearance():
    # EN3. Dress only the outer toe of each weld next to the second tool port.
    for end in ("L", "R"):
        prefix = f"V266 · 123MF{end} | "
        collar = bpy.data.objects[prefix + "Collar de acceso 2"]
        lo, hi = straight_bounds(collar)
        axis = (lo + hi) / (2 * MM)

        def dress(p):
            radial = Vector((p.x - axis.x, p.y - axis.y, 0))
            if radial.length < 5.95:
                p += radial.normalized() * ((5.95 - radial.length) * .55)

        change_points(bpy.data.objects[prefix + "Soldadura perimetral TIG"], dress)
    update()


def replace_with_plug(obj, material, axis, start, end, centre, radius):
    """Replace the locating pin or the hollow bush in its existing local frame."""
    bm = bmesh.new()
    rotation = Matrix.Rotation(math.pi / 2, 4, 'Y') if axis == 0 else Matrix.Identity(4)
    centre[axis] = (start + end) / 2
    bmesh.ops.create_cone(bm, cap_ends=True, segments=32, radius1=radius * MM, radius2=radius * MM,
                          depth=(end - start) * MM,
                          matrix=obj.matrix_world.inverted() @ Matrix.Translation(centre * MM) @ rotation)
    obj.modifiers.clear()
    obj.data = bpy.data.meshes.new("Flush plug")
    bm.to_mesh(obj.data)
    bm.free()
    obj.data.materials.append(material)
    obj.name = obj.name.replace("Espiga_delantera", "Tapon_delantero").replace("Casquillo_compresion", "Tapon_central")


def upper_fittings():
    # B1. Match the two peg collars and fill the counterbores in the centre plate.
    for i, side in enumerate(timber.SIDES, 1):
        strip = bpy.data.objects["BIP · Liston_borde_ataque_" + side]
        pin = bpy.data.objects["BIP · V11_Espiga_delantera_" + side]
        sleeve = bpy.data.objects[f"BIP · V11_Casquillo_compresion_ala_{i}"]
        for obj in (pin, sleeve):
            lo, hi = (v / MM for v in timber._box(obj))
            centre = (lo + hi) / 2
            if obj == pin:
                replace_with_plug(obj, strip.active_material, 0, -378.75, hi.x, centre, 2.06)
                tree = timber._world_bvh(strip, bpy.context.evaluated_depsgraph_get())[0]

                def nose(p):
                    if p.x < -375:
                        # Read the curved face beside the bore, at this rim vertex's height.
                        origin = Vector((-400, centre.y + 2.3, p.z)) * MM
                        p.x = tree.ray_cast(origin, (1, 0, 0))[0].x / MM + .02

                change_points(obj, nose)
            else:
                replace_with_plug(obj, strip.active_material, 2, lo.z, hi.z, centre, (hi.y - lo.y) / 2)
    update()


def shoe_reliefs():
    # W3. Allow the stacked shoe and backing plate to pass through the sheet.
    for side in timber.SIDES:
        for support, level, face in (("Cabaña", "superior", "BIP · Chapa_tubo_D_Inf_"),
                                     ("Externo", "superior", "BIP · Chapa_tubo_D_Inf_"),
                                     ("Externo", "inferior", "Chapa_tubo_D_Sup_")):
            sheet = bpy.data.objects[face + side]
            name = f"BIP · {support} {side} delantero"
            shoe = bpy.data.objects[f"{name} {level} · zapata ajustada al perfil"]
            plate = bpy.data.objects[f"{name} · placa interior {level}"]
            dg = bpy.context.evaluated_depsgraph_get()
            surface = timber._world_bvh(sheet, dg)[0]
            seats = [timber._world_bvh(obj, dg) for obj in (shoe, plate)]
            if not any(surface.overlap(tree) for tree, _, _ in seats):
                continue
            low = Vector([min(lo[i] for _, lo, _ in seats) for i in range(3)])
            high = Vector([max(hi[i] for _, _, hi in seats) for i in range(3)])
            bm = bmesh.new()
            size = high - low + Vector((.3, .3, 10)) * MM
            bmesh.ops.create_cube(bm, size=1, matrix=Matrix.Translation((low + high) / 2)
                                  @ Matrix.Diagonal((*size, 1)))
            cutter = bpy.data.meshes.new("Seat clearance")
            bm.to_mesh(cutter)
            bm.free()
            tool = bpy.data.objects.new("Seat clearance", cutter)
            bpy.context.scene.collection.objects.link(tool)
            mod = sheet.modifiers.new("Seat clearance", "BOOLEAN")
            mod.operation = "DIFFERENCE"
            mod.solver = "EXACT"
            mod.object = tool
            with bpy.context.temp_override(object=sheet, active_object=sheet):
                bpy.ops.object.modifier_apply(modifier=mod.name)
            bpy.data.objects.remove(tool, do_unlink=True)
            bpy.data.meshes.remove(cutter)
            update()
            surface = timber._world_bvh(sheet, dg)[0]
            if any(surface.overlap(tree) for tree, _, _ in seats):
                raise ValueError(f"Incomplete seat relief on {name} {level}")


def retire(obj):
    # Preserve Boolean targets and rig references in the data file.
    for field in ("hide_viewport", "hide_render"):
        obj.driver_remove(field)
        setattr(obj, field, True)


def upper_gear():
    # B2. Keep the rib doublers. The separate cabane harness is not a gear connector.
    for obj in bpy.data.objects:
        if obj.name.startswith(("BIP · B171 · ", "BIP · E172 · ")) and "Dobladillo" not in obj.name:
            retire(obj)
    update()


def sheets(scene, root, variant):
    for prefix in (("", "BIP · ") if variant == "biplane" else ("",)):
        log, notes = timber.d_tube(scene, root, D.UNIT_M, prefix=prefix, extended=variant == "glider",
                                   swept=variant.endswith("_sweep"))
        expected = 72 if variant == "glider" else 48
        if sum(action == "trimmed" for action, _ in log) != expected:
            raise ValueError(f"Unexpected cap count on {variant} {prefix}: {notes}")
        print("Sheets", prefix, notes, flush=True)


def straight_bounds(obj):
    # The moving surfaces get their sweep from a final Geometry Nodes modifier.
    points = [obj.matrix_world @ vertex.co for vertex in obj.data.vertices]
    return tuple(Vector([op(p[i] for p in points) for i in range(3)]) for op in (min, max))


def braces(prefix, surface, side):
    key = surface + "_" + side
    front = bpy.data.objects[prefix + "Liston_frontal_" + key]
    rear = bpy.data.objects[prefix + "Liston_salida_" + key]
    a, b = straight_bounds(front)
    c, d = straight_bounds(rear)
    axis = -1 if side == "Der" else 1
    stations = []
    for rib in front.parent.children_recursive:
        if rib.type != "MESH" or not rib.visible_get() or "Costilla_" + key + "_" not in rib.name:
            continue
        lo, hi = straight_bounds(rib)
        stations.append(sorted((lo.y * axis, hi.y * axis)))

    def depth(x):
        u = (x - b.x) / (c.x - b.x)
        low = a.z + (c.z - a.z) * u
        high = b.z + (d.z - b.z) * u
        return (low + high) / 2, (high - low) / 2

    stations.sort()
    count = 0
    for (_, start), (end, _) in zip(stations, stations[1:]):
        if end - start < timber.TRUSS_MIN_BAY_M / D.UNIT_M:
            continue
        count += 1
        # Same handedness in each root-to-tip frame, clear of the horn blocks.
        if count % 2:
            start, end = end, start
        name = f"{prefix}Diagonal_{key}_{count:02d}"
        obj = timber._truss_bay(name, axis * start, axis * end, b.x, c.x, 1, 2, depth,
                                timber.TRUSS_WIDTH_M / D.UNIT_M, front.active_material, front.parent)
        bm = bmesh.new()
        bm.from_mesh(obj.data)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
        bm.to_mesh(obj.data)
        bm.free()
        for modifier in front.modifiers:
            if modifier.type == "NODES" and "flecha" in modifier.name.lower():
                obj.modifiers.new(modifier.name, "NODES").node_group = modifier.node_group
    return count


def controls(variant):
    timber.control_trusses(D.UNIT_M, elevator_only=True)
    for prefix in (("", "BIP · ") if variant == "biplane" else ("",)):
        for side in timber.SIDES:
            for surface in ("Aleron", "Flap"):
                expected = 11 if variant == "glider" and surface == "Flap" else 5
                if braces(prefix, surface, side) != expected:
                    raise ValueError(f"Unexpected rib count on {prefix}{surface} {side}")
    update()


def fixed_gear():
    # G1. Keep the flats for the mounting bolts and the wheel bores square.
    def bend(p):
        p.z -= 70 * min(1, max(0, (174 - p.z) / 120))

    change_points(bpy.data.objects["V45_M_Fleje_continuo_HAN2329"], bend)
    for obj in bpy.data.objects[D.ROOT_NAME].children:
        if obj.name.startswith(("G08_", "Eje_rueda_")):
            obj.location.z -= 70 * MM
    update()
    for side in timber.SIDES:
        hub = bpy.data.objects["Rueda_principal_" + side + "_Llanta"]
        lo, hi = (p / MM for p in straight_bounds(hub))
        centre = (lo + hi) / 2

        def bore(p):
            radial = Vector((p.x - centre.x, 0, p.z - centre.z))
            r = radial.length
            if r < 3:
                # Preserve the chamfer at each mouth of the original 4.14 bore.
                radius = 2.8 if r < 2.2 else 3.12 if r < 2.7 else 3.42
                p += radial.normalized() * (radius - r)

        change_points(hub, bore)
        for end in (-1, 1):
            insert = hub.copy()
            hub.users_collection[0].objects.link(insert)
            insert.name = f"MGS · Casquillo de rueda {side} {end:+d}"
            # G4. Two bonded bushes, inserted from opposite faces. Preserve
            # the original rotating parent and provide an axial centre gap.
            origin = centre.copy()
            origin.y += end * (hi.y - lo.y) / 2
            frame = Matrix.Translation(origin * MM) @ Matrix.Rotation(-end * math.pi / 2, 4, 'X')
            turn(insert, [(2.71, -11.5), (2.79, -11.4), (2.79, -.08), (2.71, 0),
                          (2.17, 0), (2.07, -.10), (2.07, -11.4), (2.17, -11.5)],
                 hub.matrix_world.inverted() @ frame, bpy.data.objects["G08_Collarin_exterior_" + side].active_material)
    update()


def turn(obj, profile, frame, material):
    """Turn a closed radial section in mm around the supplied local Z axis."""
    n = 64
    vertices = [frame @ (Vector((r * math.cos(i * math.tau / n), r * math.sin(i * math.tau / n), z)) * MM)
                for r, z in profile for i in range(n)]
    faces = []
    for row in range(len(profile)):
        a, b = n * row, n * ((row + 1) % len(profile))
        for i in range(n):
            j = (i + 1) % n
            faces.append((a + i, a + j, b + j, b + i))
    mesh = bpy.data.meshes.new(obj.name)
    mesh.from_pydata(vertices, [], faces)
    for face in mesh.polygons:
        row = face.index // n
        face.use_smooth = profile[row][0] == profile[(row + 1) % len(profile)][0]
    mesh.update()
    mesh.materials.append(material)
    obj.data = mesh
    for mod in list(obj.modifiers):
        if mod.type != 'NODES':
            obj.modifiers.remove(mod)


def retracts():
    # G2. Compress before the leg enters the well. The shock still operates on its own pins.
    for side in ("Estribor", "Babor"):
        pivot = bpy.data.objects["R168 · Pivote 90° " + side]
        outer = bpy.data.objects["R168 · Caña portante de aluminio " + side]
        slide = bpy.data.objects.new("MGS · Corredera " + side, None)
        pivot.users_collection[0].objects.link(slide)
        slide.empty_display_size = 5 * MM
        slide.parent = pivot
        for child in pivot.children:
            if child == slide or child.name.startswith(("G168 ·", "R168 · Brazo interno", "R168 · Bulón excéntrico",
                                                       "R168 · Trunnion", "R168 · V174")):
                continue
            inverse = child.matrix_parent_inverse.copy()
            child.parent = slide
            child.matrix_parent_inverse = inverse

        inner = outer.copy()
        outer.users_collection[0].objects.link(inner)
        inner.name = "MGS · Tubo interior " + side
        inner.parent = pivot
        inner.matrix_parent_inverse = outer.matrix_parent_inverse
        # G3. The gland and plug follow the barrel. The shoulder stays with
        # the trunnion. Its two contact faces bound exactly 100 mm of stroke.
        frame = Matrix.Translation((0, 0, max(v.co.z for v in outer.data.vertices)))
        bronze = bpy.data.objects["R168 · Arandela de ojo Superior " + side].active_material
        rubber = bpy.data.objects["R168 · Neumático radial " + side].active_material
        steel = bpy.data.objects["R168 · Bulón fijo del brazo " + side].active_material

        def fitting(name, profile, material):
            part = outer.copy()
            outer.users_collection[0].objects.link(part)
            part.name = f"MGS · {name} {side}"
            turn(part, profile, frame, material)

        fitting("Guía de bronce", [(3.08, -12), (3.15, -11.9), (3.15, -2.6),
                                  (3.95, -2.6), (4.10, -2.45), (4.10, -.25), (3.85, 0),
                                  (3.38, 0), (3.38, -.85), (2.84, -.85), (2.84, -12)], bronze)
        fitting("Rascador", [(3.36, -.84), (3.36, 0), (3.19, .18), (2.80, .18),
                             (2.80, -.10), (3.01, -.37), (3.01, -.84)], rubber)
        fitting("Tope de compresión", [(3.15, -120.8), (3.15, -116), (1.70, -116), (1.70, -120.8)], steel)
        turn(inner, [(3.00, -116), (3.12, -115.88), (3.12, -112.12), (3.00, -112),
                     (2.78, -112), (2.78, .412), (1.7, .412), (1.7, -116)], frame, steel)
        turn(outer, [(3.6668, -121.952), (3.6668, -2.72), (3.55, -2.6),
                     (3.16, -2.6), (3.16, -120.8), (1.70, -120.8), (1.70, -121.952)],
             frame, outer.active_material)
        driver = slide.driver_add("location", 2).driver
        var = driver.variables.new()
        var.name = "angle"
        var.type = "TRANSFORMS"
        target = var.targets[0]
        target.id = pivot
        target.transform_type = "ROT_X"
        target.transform_space = "LOCAL_SPACE"
        driver.expression = f"{-100 * MM} * max(0,1-abs(angle)/0.35)"
    update()


def build():
    fingerprint = D.file_sha256(bpy.data.filepath)
    variant = next((k for k, spec in D.VARIANTS.items() if spec["sha256"] == fingerprint), None)
    if variant is None:
        raise ValueError("Expected a pinned Mega Stick delivery")
    scene = bpy.context.scene
    root = bpy.data.objects[D.ROOT_NAME]
    root.matrix_world = Matrix.Identity(4)
    update()
    repairs = D.apply_repairs(D.VARIANTS[variant], interior=True)
    for action, name in repairs:
        if action == "dropped":
            retire(bpy.data.objects[name])
    add_triangle_stock(scene, root)
    update()
    firewall()
    bolt_labels()
    muffler()
    ignition()
    sheets(scene, root, variant)
    controls(variant)
    if variant == "biplane":
        upper_fittings()
        upper_gear()
        shoe_reliefs()
    if variant in ("glider", "high_wing"):
        fixed_gear()
    else:
        retracts()
    engine.details("GP123_")
    weld_clearance()
    scene["mechanical_revision"] = "B"
    scene["mechanical_source_sha256"] = fingerprint
    scene["mechanical_variant"] = variant
    return repairs


if __name__ == "__main__":
    build()
    engine.save(sys.argv[sys.argv.index("--") + 1])
