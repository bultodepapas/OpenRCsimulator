"""XPL-09: export a whole Mega Stick airframe as an exploration pack (every visible part, inside and out).

    blender -b --factory-startup --disable-autoexec <master.blend> \
        --python research/exploration/export_airframe_pack.py -- --variant high_wing --out <dir>

Writes <dir>/<pack id>.glb and <dir>/<pack id>.json (openrc-exploration v1). Parts keep the master's
names (with English labels from a glossary), sit in the same model frame as the flight model
(research/mega-stick/derive_low.py: metres, nose -Z, datum at the wing-root leading edge), and carry:

- a section (wing, tail, fuselage, engine, propeller, gear) used for the first explode level;
- a system (structure, covering, controls, radio, fuel, engine, propeller, gear) used for filters;
- an explode offset: the GP123's own offsets measured by driving the master's `despiece` control,
  and for the airframe a section offset plus a radial spread from the section centre.

Materials are simple classes (wood, covering film, metal, plastic, rubber, carbon); the covering is a
translucent film so the structure reads through it, as in the delivered finish.
"""

from __future__ import annotations

import collections
import json
import math
import os
import re
import sys
import unicodedata

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "mega-stick"))
import derive_low as D  # noqa: E402
import airframe_additions  # noqa: E402  (D-tube sheeting the masters leave out)
from glossary import AIRFRAME_FUEL_PATH, NOTES_SOURCE, SYSTEM_NOTES, disambiguate, flows, label, metadata, side_of  # noqa: E402
import mechanisms  # noqa: E402

GENERATOR = "research/exploration/export_airframe_pack.py"
COVERING_RATIO = 0.04
TRIANGLE_BUDGET = 260000  # whole pack, after decimation; keeps a variant GLB near 10 MB
PART_FLOOR = 96  # parts at or under this keep every triangle
WELD_M = 1e-5  # the masters store split faces; welding lets decimation and shared normals work
DISSOLVE_DEG = 1.0  # coplanar faces within this angle merge before decimation
RADIAL = 0.45
SECTION_OFFSETS = {  # metres in the game frame (+X right, +Y nose, +Z up), full explode; rows convert to the model
    "wing_left": (-0.55, 0.0, 0.30), "wing_right": (0.55, 0.0, 0.30),
    "horizontal_tail": (0.0, -0.45, 0.25), "vertical_tail": (0.0, -0.45, 0.45),
    "engine": (0.0, 0.45, 0.0), "propeller": (0.0, 0.80, 0.0), "gear": (0.0, 0.0, -0.40),
    "core": (0.0, 0.0, 0.0),
}
SECTION_OF_GROUP = {
    "aileron_left": "wing_left", "flap_left": "wing_left", "aileron_right": "wing_right", "flap_right": "wing_right",
    "elevator": "horizontal_tail", "rudder": "vertical_tail", "spinner": "propeller", "wheel_left": "gear",
    "wheel_right": "gear", "tailwheel": "gear",
}
SYSTEM_RULES = (  # (pattern in name, system); first match wins after section rules
    (r"Servo|servo|Varilla|Horn|Brazo|Rotula|Horquilla|ENL_|W08_|V08_Caja|JR|Bisagra|CA20|Clevis|Pin_|Mando|Contraplaca|Pasador", "controls"),
    (r"E10_|V50|V51|V52|Mazo|Receptor|Cable|Conector|Antena|antena|Interruptor|Bateria|V270|Pack", "radio"),
    (r"V29_|V264|V265|Tanque|Combustible|Filtro|filtro|Manguera|Pescante|Respiradero|Llenado|Rebose", "fuel"),
)
MATERIALS = {  # class: (base colour linear, metallic, roughness, alpha); the explorer replaces XPL_* by name
    "covering": ((0.32, 0.015, 0.02), 0.0, 0.25, 0.38),
    "wood": ((0.64, 0.46, 0.28), 0.0, 0.7, 1.0),
    "balsa": ((0.78, 0.66, 0.47), 0.0, 0.8, 1.0),
    "liteply": ((0.72, 0.6, 0.42), 0.0, 0.75, 1.0),
    "spruce": ((0.74, 0.55, 0.36), 0.0, 0.7, 1.0),
    "hardwood": ((0.6, 0.42, 0.26), 0.0, 0.65, 1.0),
    "epoxy": ((0.75, 0.48, 0.12), 0.0, 0.25, 0.6),
    "brass": ((0.78, 0.6, 0.27), 1.0, 0.3, 1.0),
    "aluminium": ((0.8, 0.81, 0.83), 1.0, 0.35, 1.0),
    "steel_dark": ((0.12, 0.12, 0.13), 1.0, 0.4, 1.0),
    "ivory": ((0.82, 0.78, 0.66), 0.0, 0.5, 1.0),
    "metal": ((0.62, 0.63, 0.65), 1.0, 0.3, 1.0),
    "blue": ((0.05, 0.22, 0.65), 0.9, 0.35, 1.0),
    "black": ((0.03, 0.03, 0.035), 0.0, 0.5, 1.0),
    "white": ((0.8, 0.8, 0.78), 0.0, 0.45, 1.0),
    "rubber": ((0.025, 0.025, 0.025), 0.0, 0.85, 1.0),
    "carbon": ((0.02, 0.02, 0.022), 0.2, 0.35, 1.0),
    "red": ((0.6, 0.03, 0.03), 0.0, 0.45, 1.0),
    "plain": ((0.6, 0.6, 0.6), 0.0, 0.5, 1.0),
}


def arg(name, default=None):
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    return argv[argv.index(name) + 1] if name in argv else default


def slug(name):
    text = unicodedata.normalize("NFKD", name).encode("ascii", "ignore").decode()
    return re.sub(r"[^A-Za-z0-9]+", "_", text).strip("_").lower() or "part"


def part_target(count, system, ratio):
    if system == "covering":
        return count * COVERING_RATIO
    return count if count <= PART_FLOOR else max(PART_FLOOR, count * ratio)


def budget_ratio(counts):
    """One decimation ratio for every non-covering part, solved so the pack meets TRIANGLE_BUDGET."""
    low, high = 0.0, 1.0
    for _ in range(40):
        mid = (low + high) / 2
        if sum(part_target(c, s, mid) for c, s in counts) > TRIANGLE_BUDGET:
            high = mid
        else:
            low = mid
    return low


# Decoration, polyester and chrome films the Low tier's bake keys do not name (exploration only).
FILM_KEYS = ("Pelicula", "Película", "Decoracion", "Decoración", "Poliester", "Poliéster", "Cromo Espejo")


def material_class(material_name, system):
    """The explorer's material class for a source material: woods by species and cut, films by colour, hardware by
    finish. Order matters: the first match wins."""
    low = (material_name or "").lower()
    if system == "covering" or any(k.lower() in low for k in D.COVERING_KEYS + FILM_KEYS):
        return "covering"
    for keys, cls in ((("balsa", "madera ligera", "veta vertical"), "balsa"),
                      (("chapa", "contrachapado", "tablero", "triplex", "abedul", "canto laminado"), "liteply"),
                      (("abeto", "pino", "cordones"), "spruce"), (("haya", "tilo", "madera"), "hardwood"),
                      (("epoxi", "cola ", "adhesivo"), "epoxy"),
                      (("caucho", "goma", "neumat", "elastómero", "elastomero", "silicona"), "rubber"),
                      (("carbono", "carbon", "grafito"), "carbon"),
                      (("anodizado_azul", "azul"), "blue"), (("rojo", "carmín", "carmin"), "red"),
                      (("latón", "laton", "bronce", "cobre", "estañado", "estanado"), "brass"),
                      (("aluminio",), "aluminium"), (("pavonado", "oscurecido", "negro satinado", "zincado oscuro"), "steel_dark"),
                      (("cromo", "acero", "metal", "inox", "nikasil", "niquel", "zinc", "herraje"), "metal"),
                      (("marfil", "hueso", "beige", "crudo", "nailon natural"), "ivory"),
                      (("blanco",), "white"),
                      (("negro", "plastico", "plástico", "nailon", "nylon", "poliamida", "termorretr", "funda", "malla", "jr "), "black")):
        if any(k in low for k in keys):
            return cls
    return "plain"


def film_colour(material):
    """A covering film's colour from its Principled base colour (linear), quantised so equal films share one
    material; None when the colour is textured or absent."""
    if material is None or not material.use_nodes:
        return None
    bsdf = next((n for n in material.node_tree.nodes if n.type == "BSDF_PRINCIPLED"), None)
    if bsdf is None or bsdf.inputs["Base Color"].is_linked:
        return None
    r, g, b, _ = bsdf.inputs["Base Color"].default_value
    metallic = bsdf.inputs["Metallic"].default_value
    q = lambda v: max(0, min(255, round(v * 255 / 8) * 8))
    return "%02x%02x%02x%s" % (q(r), q(g), q(b), "m" if metallic > 0.5 else "")


def make_materials():
    made = {}
    for cls, (colour, metallic, roughness, alpha) in MATERIALS.items():
        material = bpy.data.materials.new("XPL_" + cls)
        bsdf = material.node_tree.nodes["Principled BSDF"]
        bsdf.inputs["Base Color"].default_value = (*colour, 1.0)
        bsdf.inputs["Metallic"].default_value = metallic
        bsdf.inputs["Roughness"].default_value = roughness
        bsdf.inputs["Alpha"].default_value = alpha
        if alpha < 1.0:
            material.surface_render_method = "BLENDED"
        made[cls] = material
    return made


# The master's own rigs (XPL-06 / XPL-08), sampled: root properties drive the control surfaces, servo arms and
# linkages; the embedded GP123 keeps its crank action and throttle control.
AIRFRAME_MECHANISMS = (
    dict(id="crank", label="Engine running", kind="cyclic", unit="deg", direction=-1, values=[5.0 * k for k in range(72)],
         crank="GP123_Ciguenal", source="the embedded GP123's crank action and its drivers; the propeller turns with it"),
    dict(id="throttle", label="Throttle", kind="range", unit="fraction", engine_prop="acelerador",
         values=[k / 10 for k in range(11)], source="GP123_Control_Motor acelerador"),
    dict(id="ailerons", label="Ailerons", kind="range", unit="deg", props={"aleron_der_grados": 1.0, "aleron_izq_grados": -1.0},
         values=[-20.0 + 5.0 * k for k in range(9)], source="root aleron_der_grados and aleron_izq_grados, opposite senses"),
    dict(id="elevator", label="Elevator", kind="range", unit="deg", props={"elevador_grados": 1.0},
         values=[-20.0 + 5.0 * k for k in range(9)], source="root elevador_grados"),
    dict(id="rudder", label="Rudder", kind="range", unit="deg", props={"timon_direccion_grados": 1.0},
         values=[-20.0 + 5.0 * k for k in range(9)], source="root timon_direccion_grados; the tailwheel steers with it"),
    dict(id="flaps", label="Flaps", kind="range", unit="deg", props={"flap_der_grados": 1.0, "flap_izq_grados": 1.0},
         values=[5.0 * k for k in range(5)], source="root flap_der_grados and flap_izq_grados"),
)
GAME_TO_MODEL = Matrix(((1.0, 0.0, 0.0), (0.0, 0.0, 1.0), (0.0, -1.0, 0.0)))


def settle_scene(scene, holder, **values):
    for key, value in values.items():
        holder[key] = value
    holder.update_tag()
    scene.frame_set(scene.frame_current)
    bpy.context.view_layer.update()


def sample_mechanisms(scene, root, objects, centres):
    """Every rig of the master as a pack mechanism (see research/exploration/mechanisms.py)."""
    rest = {o.name: o.matrix_world.copy() for o in objects.values()}
    rotation = GAME_TO_MODEL @ D.AXES

    def to_model(v):
        g = (D.AXES @ v) * D.UNIT_M
        return [round(g.x, 6) + 0.0, round(g.z, 6) + 0.0, round(-g.y, 6) + 0.0]
    control = bpy.data.objects.get("GP123_Control_Motor")
    out = []
    for spec in AIRFRAME_MECHANISMS:
        if "crank" in spec:
            crank = bpy.data.objects.get(spec["crank"])
            if crank is None:
                continue
            action = crank.animation_data.action if crank.animation_data else None
            if crank.animation_data:
                crank.animation_data.action = None
            start = crank.rotation_euler[1]

            def apply(value, crank=crank, start=start):
                crank.rotation_euler[1] = start + math.radians(value)
                crank.update_tag()
                settle_scene(scene, root)
            parts, visibility = mechanisms.sample(objects, rest, spec["values"], apply, to_model, rotation, (), centres)
            crank.rotation_euler[1] = start
            if action is not None:
                crank.animation_data.action = action
        elif "engine_prop" in spec:
            if control is None or spec["engine_prop"] not in control.keys():
                continue
            original = control[spec["engine_prop"]]

            def apply(value, prop=spec["engine_prop"]):
                settle_scene(scene, control, **{prop: value})
            parts, visibility = mechanisms.sample(objects, rest, spec["values"], apply, to_model, rotation, (), centres)
            settle_scene(scene, control, **{spec["engine_prop"]: original})
        else:
            original = {prop: root[prop] for prop in spec["props"]}

            def apply(value, props=spec["props"]):
                settle_scene(scene, root, **{prop: value * sign for prop, sign in props.items()})
            parts, visibility = mechanisms.sample(objects, rest, spec["values"], apply, to_model, rotation, (), centres)
            settle_scene(scene, root, **original)
        if not parts:
            continue
        row = {k: v for k, v in spec.items() if k not in ("props", "engine_prop", "crank")}
        row["parts"] = dict(sorted(parts.items()))
        out.append(row)
    return out


FIREWALL = "Mamparo_frontal_sin_perforaciones"
NOSE_DOUBLERS = ("F05_Refuerzo_lateral_morro_Der", "F05_Refuerzo_lateral_morro_Izq")
TRIANGLE_LEG_M = 0.0127  # 1/2 in balsa triangle stock


COVER_LIFT_M = 0.26  # films lift off their frame along their thickness axis
SURFACE_AFT_M = 0.14  # control surfaces slide aft off their hinges
LAYER_SPREAD = Vector((0.22, 0.5, 2.6))  # wing and tail structure (game axes: span x, chord y, height z): layers fan out vertically
CONTROL_GROUPS = ("aileron", "flap", "elevator", "rudder")


def explode_offset(section, system, group, centre, extent, section_centre):
    """XPL-09 explanatory layout in the game frame (+X right, +Y nose, +Z up). Assemblies
    move apart by SECTION_OFFSETS; then films lift off along their thinnest axis, control surfaces slide aft off
    their hinges, wing and tail structure fans out in height (spars, caps and sheeting apart from the ribs) with
    little spanwise spread, and the fuselage spreads outward."""
    base = Vector(SECTION_OFFSETS[section])
    away = centre - section_centre
    if system == "covering":
        axis = min(range(3), key=lambda i: extent[i])
        direction = Vector((0.0, 0.0, 0.0))
        direction[axis] = 1.0 if away[axis] >= 0.0 else -1.0
        local = direction * COVER_LIFT_M + away * 0.15
    elif group.startswith(CONTROL_GROUPS):
        local = Vector((0.0, -SURFACE_AFT_M, 0.0)) + away * 0.2
    elif section in ("wing_left", "wing_right", "horizontal_tail", "vertical_tail"):
        spread = LAYER_SPREAD if section != "vertical_tail" else Vector((2.6, 0.5, 0.22))
        local = Vector((away.x * spread.x, away.y * spread.y, away.z * spread.z))
    elif section == "core":
        local = Vector((away.x * 2.0, away.y * 2.0, away.z * 0.6)) * RADIAL
    else:
        local = away * RADIAL
    return base + local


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


def main():
    variant = arg("--variant", "high_wing")
    out = arg("--out")
    if out is None:
        raise SystemExit("--out is required")
    os.makedirs(out, exist_ok=True)
    spec = D.VARIANTS[variant]
    if D.file_sha256(bpy.data.filepath) != spec["sha256"]:
        raise SystemExit("unpinned master for " + variant)
    scene = bpy.data.scenes["Scene"]
    root = bpy.data.objects[D.ROOT_NAME]
    root.matrix_world = Matrix.Identity(4)
    bpy.context.view_layer.update()
    repairs = D.apply_repairs(spec, interior=True)
    additions = add_triangle_stock(scene, root)
    try:
        log, addition_notes = airframe_additions.d_tube(scene, root, D.UNIT_M)
    except Exception as error:  # a variant whose wing the generator does not read: export without, and say so
        log, addition_notes = [], ["D-tube sheeting not generated: %s" % error]
    additions += log
    for note in addition_notes:
        print("[additions]", note)
    added = {name for kind, name in additions if kind == "added"}
    visible = sorted((o for o in scene.objects if o.type == "MESH" and o.visible_get() and D.ROOT_NAME in D.ancestors(o)),
                     key=lambda o: o.name)
    depsgraph = bpy.context.evaluated_depsgraph_get()
    verts, tris, owner = D.gather(visible, depsgraph)
    wing = [o for o in visible if o.name in spec["wing_objects"]]
    wv, _, _ = D.gather(wing, depsgraph)
    band = wv[np.abs(wv[:, 1]) < 0.6]
    le_x = float(band[:, 0].min())
    datum = Vector((le_x, 0.0, float(band[band[:, 0] < le_x + 0.004][:, 2].mean())))
    to_game = Matrix.Translation(-(D.AXES @ datum) * D.UNIT_M) @ Matrix.Scale(D.UNIT_M, 4) @ D.AXES.to_4x4()
    gear_moved_m = 0.0
    if spec.get("gear") == "r168":
        # As in the flight model: the drawn legs stand behind the CG; move the whole gear forward (not stretched).
        shift = D.gear_shift(visible, le_x)
        movers = [o for o in bpy.data.objects if o.name.startswith(D.R168_PREFIXES)]
        names = set(o.name for o in movers)
        for obj in movers:
            if obj.parent is None or obj.parent.name not in names:
                obj.matrix_world = Matrix.Translation((shift, 0.0, 0.0)) @ obj.matrix_world
        bpy.context.view_layer.update()
        gear_moved_m = -shift * D.UNIT_M

    def model(v):  # Blender game frame (x right, y nose, z up) -> glTF/Godot (x, z, -y)
        return [round(v.x, 6) + 0.0, round(v.z, 6) + 0.0, round(-v.y, 6) + 0.0]

    # Engine offsets: the master's own explode control, measured.
    control = bpy.data.objects.get("GP123_Control_Motor")
    engine_delta = {}
    if control is not None and "despiece" in control.keys():
        def settle(value):
            control["despiece"] = value
            control.update_tag()
            scene.frame_set(scene.frame_current)
            bpy.context.view_layer.update()
            return {o.name: (to_game @ o.matrix_world.translation) for o in visible}
        before, after = settle(0.0), settle(1.0)
        settle(0.0)
        engine_delta = {name: after[name] - before[name] for name in before if (after[name] - before[name]).length > 1e-6}

    rows, parts = [], []
    for index, obj in enumerate(visible):
        mask = owner == index
        if not mask.any():
            continue
        centre_root = Vector(verts[np.unique(tris[mask])].mean(0))
        group = D.classify(obj, centre_root)
        section = SECTION_OF_GROUP.get(group, group)
        if section not in SECTION_OFFSETS:
            section = "core"
        names = " ".join([obj.name] + [c.name for c in obj.users_collection])
        if group in ("propeller", "spinner"):
            system = "propeller"
        elif group == "engine":
            system = "engine"
        elif section == "gear":
            system = "gear"
        elif D.is_covering(obj) and all(D.is_covering_material(s.material) for s in obj.material_slots if s.material):
            system = "covering"
        else:
            system = next((s for pattern, s in SYSTEM_RULES if re.search(pattern, names, re.IGNORECASE)), "structure")
        parts.append((obj, section, system, group))
    # Section centres in the model frame, for the radial spread.
    centres = collections.defaultdict(list)
    built = []
    materials = make_materials()
    export = bpy.data.collections.new("EXPORT_exploration")
    scene.collection.children.link(export)
    pack_root = bpy.data.objects.new("MegaStick_" + variant, None)
    export.objects.link(pack_root)
    used = set()
    triangles = 0
    staged = []
    for obj, section, system, group in parts:
        mesh = bpy.data.meshes.new_from_object(obj.evaluated_get(depsgraph), depsgraph=depsgraph)
        mesh.transform(to_game @ obj.matrix_world)
        weld = bmesh.new()
        weld.from_mesh(mesh)
        bmesh.ops.remove_doubles(weld, verts=weld.verts, dist=WELD_M)
        # Laser-cut plywood and balsa parts are flat: merging coplanar faces first keeps their outlines exact and
        # leaves the triangle budget to curved parts; collapse decimation on raw plates folds them into stars.
        bmesh.ops.dissolve_limit(weld, angle_limit=math.radians(DISSOLVE_DEG), use_dissolve_boundaries=False,
                                 verts=weld.verts, edges=weld.edges, delimit={"MATERIAL"})
        weld.to_mesh(mesh)
        weld.free()
        mesh.calc_loop_triangles()
        count = len(mesh.loop_triangles)
        if count == 0:
            bpy.data.meshes.remove(mesh)
            continue
        staged.append((obj, section, system, group, mesh, count))
    ratio = budget_ratio([(count, system) for _, _, system, _, _, count in staged])
    for obj, section, system, group, mesh, count in staged:
        node_id = slug(obj.name)
        while node_id in used:
            node_id += "_x"
        used.add(node_id)
        copy = bpy.data.objects.new(node_id, mesh)
        export.objects.link(copy)
        target = part_target(count, system, ratio)
        if target < count:
            modifier = copy.modifiers.new("decimate", "DECIMATE")
            modifier.decimate_type = "COLLAPSE"
            modifier.ratio = max(target / count, 0.01)
            reduced = bpy.data.meshes.new_from_object(copy.evaluated_get(bpy.context.evaluated_depsgraph_get()))
            copy.modifiers.clear()
            copy.data = reduced
            reduced.calc_loop_triangles()
            count = len(reduced.loop_triangles)
        classes = []
        for slot in obj.material_slots:
            cls = material_class(slot.material.name if slot.material else "", system)
            if cls == "covering":
                colour = film_colour(slot.material)
                cls = "covering_" + colour if colour else cls
            classes.append(cls)
        classes = classes or ["plain"]
        copy.data.materials.clear()
        order = sorted(set(classes))
        for cls in order:
            if cls not in materials:  # a film colour: the covering class in that colour
                film = bpy.data.materials.new("XPL_" + cls)
                bsdf = film.node_tree.nodes["Principled BSDF"]
                hexa = cls[len("covering_"):]
                rgb = [int(hexa[i:i + 2], 16) / 255 for i in (0, 2, 4)]
                bsdf.inputs["Base Color"].default_value = (*rgb, 1.0)
                bsdf.inputs["Metallic"].default_value = 1.0 if hexa.endswith("m") else 0.0
                bsdf.inputs["Roughness"].default_value = 0.25
                bsdf.inputs["Alpha"].default_value = MATERIALS["covering"][3]
                film.surface_render_method = "BLENDED"
                materials[cls] = film
            copy.data.materials.append(materials[cls])
        if copy.data.polygons:
            remap = np.array([order.index(c) for c in classes], np.int64)
            indices = np.empty(len(copy.data.polygons), np.int64)
            copy.data.polygons.foreach_get("material_index", indices)
            copy.data.polygons.foreach_set("material_index", remap[np.clip(indices, 0, len(remap) - 1)])
        corners = [Vector(c) for c in copy.bound_box]
        centre = sum(corners, Vector()) / 8
        extent = Vector([max(c[i] for c in corners) - min(c[i] for c in corners) for i in range(3)])
        copy.data.transform(Matrix.Translation(-centre))
        copy.matrix_world = Matrix.Translation(centre)
        copy.parent = pack_root
        copy.data.shade_smooth()
        copy.data.set_sharp_from_angle(angle=math.radians(35))
        triangles += count
        centres[section].append(centre)
        built.append((obj, node_id, section, system, group, centre, extent, count))
    section_centre = {s: sum(v, Vector()) / len(v) for s, v in centres.items()}
    for obj, node_id, section, system, group, centre, extent, count in built:
        side = side_of(centre.x)
        if obj.name in engine_delta:
            offset = engine_delta[obj.name] + Vector(SECTION_OFFSETS[section])
        else:
            offset = explode_offset(section, system, group, centre, extent, section_centre[section])
        mass = obj.get("masa_g")
        rows.append({
            "id": node_id, "node": node_id, "source_name": obj.name, "label": label(obj.name, side),
            "assembly": section, "system": system, "effect": False,
            "material": metadata(obj.get("material")) if isinstance(obj.get("material"), str) else None,
            "process": metadata(obj.get("proceso")) if isinstance(obj.get("proceso"), str) else None,
            "standard": metadata(obj.get("norma")) if isinstance(obj.get("norma"), str) else None,
            "mass": None if not isinstance(mass, (int, float)) else {
                "value": round(float(mass), 3), "unit": "g", "kind": "as_modelled",
                "source": "master part metadata; the author marks it inherited and unverified"},
            "seat": model(centre), "explode": model(offset), "triangles": count,
        })
        if obj.name in added:  # generated here, not in the master: say so on the label and the part card
            rows[-1]["label"] = re.sub(r" \((left|right)\)$", r", \1", rows[-1]["label"]) + " (added)"
            rows[-1]["added"] = True
            rows[-1]["process"] = "Generated by " + airframe_additions.GENERATOR if obj.name.startswith("Chapa_tubo_D") \
                else "Generated by " + GENERATOR
        source_text = {k: obj.get(key) for k, key in (("material", "material"), ("process", "proceso"), ("standard", "norma"))
                       if isinstance(obj.get(key), str) and metadata(obj.get(key)) != obj.get(key)}
        if source_text:
            rows[-1]["source_text"] = source_text
    # The masters number spar-web bays from the tip on one side and from the root on the other: count from the root.
    webs = collections.defaultdict(list)
    for row in rows:
        match = re.match(r"Larguero([12])_alma_(Der|Izq)_", row["source_name"])
        if match:
            webs[match.groups()].append(row)
    for (spar, _), group in webs.items():
        for bay, row in enumerate(sorted(group, key=lambda r: abs(r["seat"][0])), start=1):
            side = side_of(row["seat"][0])
            row["label"] = "%s spar web, bay %d" % ("Main" if spar == "1" else "Rear", bay) + (" (%s)" % side if side else "")
    for row, text in zip(rows, disambiguate([r["label"] for r in rows])):
        row["label"] = text
    game_to_master = to_game.inverted()
    mechanism_rows = sample_mechanisms(scene, root, {node_id: obj for obj, node_id, *_ in built},
                                       {node_id: game_to_master @ centre for _, node_id, _, _, _, centre, _, _ in built})
    for obj in list(scene.objects):
        if obj.name not in {o.name for o in export.objects}:
            bpy.data.objects.remove(obj, do_unlink=True)
    for other in [s for s in bpy.data.scenes if s != scene]:  # the masters carry presentation scenes too
        bpy.data.scenes.remove(other)
    pack_id = spec["pack_id"]
    glb = os.path.join(out, pack_id + ".glb")
    bpy.ops.export_scene.gltf(filepath=glb, export_format="GLB", use_selection=False, export_extras=True,
                              export_yup=True, export_apply=False, export_animations=False, export_cameras=False,
                              export_lights=False, export_texcoords=False, export_normals=True,
                              use_active_scene=True)
    order = [s for s in ("core", "wing_left", "wing_right", "horizontal_tail", "vertical_tail", "gear", "engine", "propeller")
             if any(r["assembly"] == s for r in rows)]
    systems = [s for s in ("structure", "covering", "controls", "radio", "fuel", "engine", "propeller", "gear")
               if any(r["system"] == s for r in rows)]
    pack = {
        "format": "openrc-exploration v1", "id": pack_id, "title": spec["title"], "generator": GENERATOR,
        "source": {"file": spec["file"], "sha256": spec["sha256"], "blender": bpy.app.version_string},
        "asset": {"path": "res://assets/exploration/mega-stick/%s.glb" % pack_id, "root_node": pack_root.name},
        "units": "m", "axes": {"right": "+X", "up": "+Y", "forward": "-Z"},
        "assemblies": order, "systems": systems, "mechanisms": mechanism_rows,
        "notes": {"systems": {s: SYSTEM_NOTES[s] for s in systems if s in SYSTEM_NOTES}, "source": NOTES_SOURCE},
        "flows": flows(AIRFRAME_FUEL_PATH, {r["id"] for r in rows}),
        "explode": {"vector": "GP123 parts: the master's despiece control measured; airframe: section offset plus radial spread",
                    "levels": {"assemblies": [0.0, 0.5], "parts": [0.5, 1.0]}},
        "triangles": triangles, "parts": rows,
        "limits": [
            "Interpretive digital model: interior positions and dimensions are inferred by the author.",
            "Part materials, processes and masses are inherited metadata, not verified for calculation.",
            "Airframe explode offsets are an explanatory layout, not a disassembly path.",
            "Parts are welded and decimated to a %d-triangle budget for interactive use; covering film keeps %d %% of its triangles." % (TRIANGLE_BUDGET, round(COVERING_RATIO * 100)),
            "Labels are English glossary renderings of the source names; sides come from geometry.",
        ] + ([f"The wing-mounted main legs stand {gear_moved_m * 1000:.0f} mm further forward than drawn, as in the "
              "flight model (drawn behind the CG); they are not lengthened here."] if gear_moved_m else []) + (
            [f"Design repairs: {len(repairs)} parts dropped, turned to the underside or moved into contact "
             "(research/mega-stick/derive_low.py apply_repairs)."] if repairs else []) + (
            [f"Parts marked (added) are generated where the master has none ({len(added)}: firewall triangle stock, "
             "D-tube sheeting); rib cap strips are trimmed back to the main spar under the sheeting and the covering "
             "lies on it there instead of sagging between ribs (" + airframe_additions.GENERATOR + ")."] if added else []) + [
            "D-tube sheeting not generated: " + n.split(": ", 1)[1] for n in addition_notes if n.startswith("D-tube")],
    }
    with open(os.path.join(out, pack_id + ".json"), "w", encoding="utf-8", newline="\n") as handle:
        handle.write(json.dumps(pack, ensure_ascii=False, indent=1) + "\n")
    print("EXPORT_AIRFRAME_DONE", variant, len(rows), "parts", triangles, "triangles")


if __name__ == "__main__":
    main()
