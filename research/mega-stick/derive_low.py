"""MGS-02/03: derive the Mega Stick Low-tier game model from the high-wing Ultra Stick master.

Run inside the pinned Blender 5.2.2 on a host with at least 16 GB of RAM and, for the bake, a GPU:

    blender -b --factory-startup --disable-autoexec <Ultra_Stick_Lite_V249_Ala_Alta.blend> \
        --python research/mega-stick/derive_low.py -- --out <dir>

Writes <dir>/<catalog id>-low.glb, <dir>/<catalog id>-low-atlas.png and <dir>/derive-low-report.json (--variant picks the master).
The master is never saved. Steps:

1. Verify the master hash; put the aircraft root at the origin with zero attitude (root-local frame).
2. Find what can be seen from outside: cast rays from 120 directions with every surface opaque.
3. Assign each seen object to a group: a control surface (by its CTRL_* pivot), the propeller and
   spinner, a wheel, the engine, the gear, or a fixed section (core, wings, tail).
4. Airframe groups: join, voxel-remesh into a closed skin, drop shells no ray reaches, decimate,
   unwrap, and bake the master's surface colour into one shared atlas (selected-to-active).
   Mechanical groups (engine, propeller, spinner, wheels, gear) keep their own decimated meshes
   with simple metal, rubber, carbon or plastic materials chosen from the source material names.
5. Measure each control pivot by driving the master's own control properties, build *_hinge
   nodes whose local +X turns the surface in the app's positive sense, a thrust frame from the
   crankshaft's animated axis, and wheel axle nodes. split_tailwheel.py then moves the tail wheel's
   wire and collar from its axle to a steering pivot, so only the wheel spins.
6. Convert to metres in the glTF frame (+X right, +Y up, nose -Z after export) about datum D0,
   tag every mesh and pivot with `openrc_section`, and export one GLB.

The source names Izq/Babor for parts at +Y, which is the pilot's right in the master's
right-handed frame (nose -X, up +Z). Sides here come from geometry, not names.
"""

from __future__ import annotations

import collections
import hashlib
import json
import math
import os
import pathlib
import sys
import time

import bpy
import numpy as np
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import split_tailwheel  # noqa: E402

GENERATOR = "research/mega-stick/derive_low.py"
MASTER_SHA256 = "0db1b168af237fafd1490e9f019ac999c7afa968357d9487bed39258c3c2af1a"
WING_OBJECTS = ("Ala_fija_Der", "Ala_fija_Izq")
# The six final airframes of the delivery (assets/source-deliveries/ultra-stick-delivery).
# MGS-17: with the wing-mounted retracts the 26 in disc still reaches 17 mm below the main wheels with the datum level
# (tail up on the takeoff roll) at 70 mm; 100 mm leaves about 13 mm (docs/research/mega-stick/2026-12-17-assembly-audit.md).
R168_GEAR_RAISE_M = 0.100
# MGS-16: forward rake of the R168 legs at the axle (shear below the leg mount), setting the angle from the main-wheel
# contact to the full-tank CG in the level attitude (Raymer's tail-dragger range 16–25°). Without rake: low wing 11.7°,
# 5° forward sweep 4.3°, biplane 1.8°; the 7.5° aft sweep has 22.1° and the high wing 23.2°. Chosen from a sweep of
# the contacts in the physics data (test_mega_stick_variants_ground.gd procedure): the low wing and forward sweep at 22°
# (at 16–18° the 26 in disc touches after a throttle cut at 12 m/s with neutral elevator); the biplane's 112 mm was
# chosen at 16° while its data placed the CG 62 mm too high (the lower wing's height was then measured on a mesh that
# held both wings). With the upper wing in its own group the CG height is right and the wheels stand 18.4° ahead; its
# roll-out after a cut at 7 m/s (below its 11 m/s three-point lift-off) passes without a ground loop.
VARIANTS = {
    "high_wing": dict(sha256=MASTER_SHA256, file="Ultra_Stick_Lite_V249_Ala_Alta.blend",
                      catalog_id="mega-stick", pack_id="mega-stick", title="Mega Stick · high wing",
                      wing_objects=WING_OBJECTS, wing_rule="high"),
    "low_wing": dict(sha256="0320ae1b821a780433df88b6aa9e5c5522a94c43c4f107b825137955cfb9d56a",
                     file="Ultra_Stick_Lite_V249_Ala_Baja_Recta.blend", catalog_id="mega-stick-low-wing",
                     pack_id="mega-stick-low-wing", title="Mega Stick · low wing", wing_objects=WING_OBJECTS,
                     wing_rule="band", gear="r168", gear_raise_m=R168_GEAR_RAISE_M, gear_rake_m=0.064),
    "forward_sweep": dict(sha256="06ffea2dedbb2460f9df3fcb2b73ba8277f70a8fc63043d19ea13f1b85729732",
                          file="Ultra_Stick_Lite_V249_Ala_Baja_Flecha_Adelante_5.blend",
                          catalog_id="mega-stick-forward-sweep", pack_id="mega-stick-forward-sweep",
                          title="Mega Stick · 5° forward sweep", wing_objects=WING_OBJECTS, wing_rule="band",
                          gear="r168", gear_raise_m=R168_GEAR_RAISE_M, gear_rake_m=0.107),
    "aft_sweep": dict(sha256="95ec0d93689d4681fef55ec52f8263a7bdd529d247f677dd780d7fb62d7a9a58",
                      file="Ultra_Stick_Lite_V249_Ala_Baja_Flecha_Atras_7_5.blend",
                      catalog_id="mega-stick-aft-sweep", pack_id="mega-stick-aft-sweep",
                      title="Mega Stick · 7.5° aft sweep", wing_objects=WING_OBJECTS, wing_rule="band",
                      gear="r168", gear_raise_m=R168_GEAR_RAISE_M),
    "glider": dict(sha256="598cd27b790ee4fcdf452af9fe721facbe3bbe2b7e6cceeb60205043e2f89388",
                   file="Ultra_Stick_V272_Ala_Alta_Planeadora.blend", catalog_id="mega-stick-glider",
                   pack_id="mega-stick-glider", title="Mega Stick · extended high wing", wing_objects=WING_OBJECTS,
                   wing_rule="high", wing_target=8000),
    "biplane": dict(sha256="e439469796a3d24a2ccb605072d90083b6b38d2eff688ff0adb416364b9b82e6",
                    file="Ultra_Stick_V283_Biplano.blend", catalog_id="mega-stick-biplane",
                    pack_id="mega-stick-biplane", title="Mega Stick · biplane", wing_objects=WING_OBJECTS,
                    wing_rule="band", upper_prefix="BIP · ", gear="r168", gear_raise_m=R168_GEAR_RAISE_M, gear_rake_m=0.112, wing_target=6000,
                    upper_driver="BIP · MANDOS SUPERIORES · grados",
                    # The upper wing is a copy of the low wing and carries hardware that only the low wing uses:
                    # the fuselage receptor doublers float 70-120 mm above it, and the harness connectors face up
                    # at its root, away from the cabane the leads run down. MGS-17: its copy also left the author's
                    # boolean cutters and drilling helpers ("Útil", "UTIL": 74 boxes and cylinders) visible.
                    # MGS-17: the upper wing's four-channel module is a placeholder box with its four connector
                    # sets (housing, plug, lock) drawn inside it; they move aft to plug in at its rear face.
                    repairs=dict(drop=("BIP · Refuerzo_receptor_", "BIP · G168 · Útil oculto", "BIP · B171 · Útil",
                                       "BIP · E172 · Útil", "BIP · Útil ", "BIP · UTIL "),
                                 move=((("BIP · Conector módulo ",), (0.021, 0.0, 0.0)),),
                                 to_underside=("BIP · E172 · ",),
                                 plane=("BIP · Ala_fija_Der", "BIP · Ala_fija_Izq"))),
}
ROOT_NAME = "AVION_ULTRA_STICK"
UNIT_M = 0.206  # author's convention: 206 mm per model unit
# Master root-local (+X aft, +Y pilot's right, +Z up) -> Blender game frame (+X right, +Y nose, +Z up).
AXES = Matrix(((0.0, 1.0, 0.0), (-1.0, 0.0, 0.0), (0.0, 0.0, 1.0)))
SURVEY_DIRECTIONS = 120
SURVEY_STEP = 0.04  # model units between parallel rays (8.2 mm)
MIN_HITS = 20
VOXEL = 0.0125  # model units (2.6 mm)
SHEET = 0.008  # model units (1.6 mm) of thickness given to open sheets before remeshing
# Owner decision MGS-D3 (2026-12-17): GP123 with a 26x12 three-blade propeller and the main gear
# raised 70 mm for clearance. The drawn propeller is scaled about its hub; the main gear strap is
# stretched below its mount and the wheels follow it down.
PROPELLER_DIAMETER_M = 26 * 0.0254
GEAR_RAISE_M = 0.070  # strap gear; a variant may set gear_raise_m
ATLAS = 2048
TARGETS = {  # triangles after decimation
    "core": 14000, "wing_left": 6000, "wing_right": 6000, "horizontal_tail": 3000, "vertical_tail": 2000,
    "aileron_left": 1200, "aileron_right": 1200, "flap_left": 1200, "flap_right": 1200,
    "elevator": 2000, "rudder": 1500,
    "engine": 20000, "propeller": 2500, "spinner": 1500, "wheel_left": 1500, "wheel_right": 1500,
    "tailwheel": 800, "gear": 3000,
    "aileron_upper_left": 1200, "aileron_upper_right": 1200, "flap_upper_left": 1200, "flap_upper_right": 1200,
    "wing_upper": 10000,
}
SKIN_GROUPS = ("core", "wing_left", "wing_right", "horizontal_tail", "vertical_tail", "aileron_left",
               "aileron_right", "flap_left", "flap_right", "elevator", "rudder",
               "aileron_upper_left", "aileron_upper_right", "flap_upper_left", "flap_upper_right", "wing_upper")
SECTIONS = {
    "core": "core", "wing_left": "wing_left", "wing_right": "wing_right", "horizontal_tail": "horizontal_tail",
    "vertical_tail": "vertical_tail", "aileron_left": "wing_left", "aileron_right": "wing_right",
    "flap_left": "wing_left", "flap_right": "wing_right", "elevator": "horizontal_tail", "rudder": "vertical_tail",
    "engine": "engine", "propeller": "propeller", "spinner": "propeller", "wheel_left": "gear", "wheel_right": "gear",
    "tailwheel": "gear", "gear": "gear",
    # MGS-16: the biplane's upper wing, its cabane and interplane struts break away as one piece ("wing_center"): a
    # crash box spanning both wings of one side would be mostly air (test_crash_wreck: it pushed the core underground).
    "wing_upper": "wing_center",
    "aileron_upper_left": "wing_center", "aileron_upper_right": "wing_center",
    "flap_upper_left": "wing_center", "flap_upper_right": "wing_center",
}
# Control pivots, the root property that drives each one, and the app's positive sense.
CONTROLS = {
    "CTRL_Aleron_Der": ("aleron_der_grados", "aileron"),
    "CTRL_Aleron_Izq": ("aleron_izq_grados", "aileron"),
    "CTRL_Flap_Der": ("flap_der_grados", "flap"),
    "CTRL_Flap_Izq": ("flap_izq_grados", "flap"),
    "CTRL_Elevador": ("elevador_grados", "elevator"),
    "CTRL_Timon_direccion": ("timon_direccion_grados", "rudder"),
}
TAILWHEEL_PARTS = ("Alambre_rueda_cola", "Collarin_eje_cola", "Collarin_rueda_cola", "Rueda_cola", "V46_",
                   "Soporte_ruedacola", "Casquillo_direccion_cola", "Tornillo_soporte_cola", "G09_")
GEAR_PREFIXES = ("V45_", "V141_M_", "Eje_rueda", "Placa_tren", "G08_", "Pantalon", "23_", "V63", "V18_Servicio_tren")
R168_PREFIXES = ("R168 · ", "V176 · ", "V177 · ")
R168_WHEEL = ("R168 · Neumático radial", "R168 · Rin torneado")
R168_LEG = "R168 · Caña portante"
R168_LEG_BEHIND_LE = 0.10  # model units (21 mm): where the moved leg stands behind the wing-root leading edge
ENGINE_PREFIXES = ("GP123_", "V266", "V267", "V61_", "V29_Carburador")


def arg(name, default=None):
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    return argv[argv.index(name) + 1] if name in argv else default


def rss_mb():
    try:
        with open("/proc/self/status") as status:
            return next(int(line.split()[1]) // 1024 for line in status if line.startswith("VmRSS"))
    except OSError:
        try:
            import ctypes
            from ctypes import wintypes

            class Counters(ctypes.Structure):
                _fields_ = [("cb", wintypes.DWORD), ("PageFaultCount", wintypes.DWORD)] + [
                    (n, ctypes.c_size_t) for n in ("PeakWorkingSetSize", "WorkingSetSize", "QuotaPeakPagedPoolUsage",
                                                   "QuotaPagedPoolUsage", "QuotaPeakNonPagedPoolUsage",
                                                   "QuotaNonPagedPoolUsage", "PagefileUsage", "PeakPagefileUsage")]
            counters = Counters()
            counters.cb = ctypes.sizeof(Counters)
            ctypes.windll.psapi.GetProcessMemoryInfo(ctypes.windll.kernel32.GetCurrentProcess(), ctypes.byref(counters),
                                                     counters.cb)
            return counters.PeakWorkingSetSize // (1 << 20)
        except Exception:
            return -1


def log(*parts):
    print("[derive_low %6.1fs]" % (time.time() - T0), *parts, flush=True)


def file_sha256(path):
    digest = hashlib.sha256()
    with open(path, "rb") as source:
        for block in iter(lambda: source.read(1 << 20), b""):
            digest.update(block)
    return digest.hexdigest()


def ancestors(obj):
    chain = []
    while obj.parent is not None:
        obj = obj.parent
        chain.append(obj.name)
    return chain


def gather(objects, depsgraph):
    """World-space triangles of the evaluated meshes, with the owning object index per triangle."""
    verts, tris, owner, offset = [], [], [], 0
    for index, obj in enumerate(objects):
        evaluated = obj.evaluated_get(depsgraph)
        mesh = evaluated.to_mesh()
        mesh.calc_loop_triangles()
        count_v, count_t = len(mesh.vertices), len(mesh.loop_triangles)
        if count_t:
            co = np.empty(count_v * 3, np.float64)
            mesh.vertices.foreach_get("co", co)
            co = co.reshape(-1, 3)
            matrix = np.array(obj.matrix_world, dtype=np.float64)
            co = co @ matrix[:3, :3].T + matrix[:3, 3]
            tri = np.empty(count_t * 3, np.int64)
            mesh.loop_triangles.foreach_get("vertices", tri)
            verts.append(co)
            tris.append(tri.reshape(-1, 3) + offset)
            owner.append(np.full(count_t, index, np.int64))
            offset += count_v
        evaluated.to_mesh_clear()
    return np.concatenate(verts), np.concatenate(tris), np.concatenate(owner)


def survey(verts, tris, owner, count, directions=SURVEY_DIRECTIONS, step=SURVEY_STEP):
    """Rays from a sphere of viewpoints; returns first-hit counts per owner index."""
    bvh = BVHTree.FromPolygons(verts.tolist(), tris.tolist(), all_triangles=True)
    low, high = verts.min(0), verts.max(0)
    centre = Vector((low + high) / 2)
    radius = float(np.linalg.norm(high - low) / 2) * 1.02
    hits = np.zeros(count, np.int64)
    golden = math.pi * (3 - math.sqrt(5))
    n = int(2 * radius / step)
    for k in range(directions):
        z = 1 - 2 * (k + 0.5) / directions
        ring = math.sqrt(1 - z * z)
        d = Vector((ring * math.cos(golden * k), ring * math.sin(golden * k), z))
        u = d.orthogonal().normalized()
        w = d.cross(u).normalized()
        start = centre - d * (radius * 1.5)
        for i in range(n):
            a = -radius + (i + 0.5) * step
            for j in range(n):
                b = -radius + (j + 0.5) * step
                _, _, face, _ = bvh.ray_cast(start + u * a + w * b, d, radius * 4)
                if face is not None:
                    hits[owner[face]] += 1
    return hits


def modify_installation(group, obj, hub, axis, drawn_diameter_m, mount_z, wheels):
    """Owner decision MGS-D3 applied to the derived meshes (master units, root-local)."""
    mesh = obj.data
    co = np.empty(len(mesh.vertices) * 3, np.float64)
    mesh.vertices.foreach_get("co", co)
    co = co.reshape(-1, 3)
    if group == "propeller":
        # Scale the blades, bolts and plate about the hub to the 26 in disc.
        factor = PROPELLER_DIAMETER_M / drawn_diameter_m
        co = np.array(hub) + (co - np.array(hub)) * factor
    elif group in ("wheel_left", "wheel_right"):
        co[:, 2] -= GEAR_RAISE_M / UNIT_M
        co[:, 0] += GEAR_SHIFT_X + GEAR_RAKE_X
    elif group == "gear":
        # Stretch everything below the strap mount (strap legs, axles, nuts) linearly so the axle
        # ends GEAR_RAISE_M lower; parts at or above the mount stay where they are.
        axle_z = min(w[0].z for k, w in wheels.items() if k != "tailwheel") + GEAR_RAISE_M / UNIT_M
        span = mount_z - axle_z
        scale = (span + GEAR_RAISE_M / UNIT_M) / span
        below = co[:, 2] < mount_z
        main = np.abs(co[:, 0] - (wheels["wheel_left"][0].x - GEAR_SHIFT_X - GEAR_RAKE_X)) < 0.6  # not the tail wheel
        sel = below & main
        co[sel, 2] = mount_z - (mount_z - co[sel, 2]) * scale
        if GEAR_RAKE_X:
            # Rake the legs: shear below the mount, zero at the mount and the full rake at the axle and below it.
            depth = np.minimum((mount_z - co[sel, 2]) / (mount_z - (axle_z - GEAR_RAISE_M / UNIT_M)), 1.0)
            co[sel, 0] += GEAR_RAKE_X * depth
        co[main, 0] += GEAR_SHIFT_X
    else:
        return
    mesh.vertices.foreach_set("co", co.ravel())
    mesh.update()


def classify(obj, centre, upper_group=True):
    """Low-tier group of a master part. upper_group=False keeps the biplane's upper-wing parts in the side wing
    or core by geometry, as the exploration packs file them (research/exploration/export_airframe_pack.py)."""
    name = obj.name
    chain = ancestors(obj)
    side = "right" if centre.y > 0 else "left"  # +Y is the pilot's right
    if "V59_EJE_HELICE" in chain or "GP123_Ciguenal" in chain or name.startswith("GP123_Buje"):
        return "spinner" if name.startswith("V62_") else "propeller"
    if any(n.startswith("G08_Eje_giro") for n in chain):
        return "wheel_" + side
    if name.startswith(TAILWHEEL_PARTS) or any(n.startswith("G09_") for n in chain):
        return "tailwheel"
    if UPPER_PREFIX and (UPPER_PREFIX + "CTRL_Aleron_Der" in chain or UPPER_PREFIX + "CTRL_Aleron_Izq" in chain):
        return "aileron_upper_" + side
    if UPPER_PREFIX and (UPPER_PREFIX + "CTRL_Flap_Der" in chain or UPPER_PREFIX + "CTRL_Flap_Izq" in chain):
        return "flap_upper_" + side
    if upper_group and UPPER_PREFIX and name.startswith(UPPER_PREFIX):  # upper wing, cabane, interplane struts
        return "wing_upper"
    if "CTRL_Aleron_Der" in chain or "CTRL_Aleron_Izq" in chain:
        return "aileron_" + side
    if "CTRL_Flap_Der" in chain or "CTRL_Flap_Izq" in chain:
        return "flap_" + side
    if "CTRL_Elevador" in chain:
        return "elevator"
    if "CTRL_Timon_direccion" in chain:
        return "rudder"
    if "GP123_Montaje" in chain or name.startswith(ENGINE_PREFIXES):
        return "engine"
    if name.startswith("MGS · "):  # telescopic fittings (rotating bushes matched by G08 above)
        return "gear"
    if name.startswith(R168_PREFIXES):  # the low wings' wing-mounted trailing-link legs
        return ("wheel_" + side) if name.startswith(R168_WHEEL) else "gear"
    if name.startswith(GEAR_PREFIXES) or name.startswith(("Rueda_principal",)):
        return "gear"
    if "Estabilizador" in name:
        return "horizontal_tail"
    if "Deriva" in name:
        return "vertical_tail"
    if WING_BANDS is None:  # the high-wing masters keep the rule their committed Low tier was built with
        if centre.z > 1.45 and abs(centre.y) > 0.42 and centre.x < 2.0:
            return "wing_" + side
    elif abs(centre.y) > 0.42 and any(lo[0] <= centre.x <= hi[0] and lo[2] <= centre.z <= hi[2] for lo, hi in WING_BANDS):
        return "wing_" + side
    return "core"


MATERIAL_CLASSES = (  # (keywords, class)
    (("caucho", "goma", "rubber", "neumat"), "rubber"),
    (("carbono", "carbon", "grafito"), "carbon"),
    (("cromo", "aluminio", "acero", "metal", "inox", "nikasil", "laton", "latón", "bronce", "titanio",
      "niquel", "níquel", "zinc", "cobre"), "metal"),
    (("anodizado_azul", "azul"), "blue"),
    (("negro", "plastico", "plástico", "nailon", "nylon", "termorretr", "funda", "malla"), "black"),
    (("madera", "balsa", "contrachapado", "chapa", "triplex"), "wood"),
)
MATERIAL_LOOK = {  # base colour (linear), metallic, roughness
    "metal": ((0.62, 0.63, 0.65), 1.0, 0.32),
    "blue": ((0.05, 0.22, 0.65), 0.9, 0.35),
    "rubber": ((0.025, 0.025, 0.025), 0.0, 0.85),
    "carbon": ((0.018, 0.018, 0.02), 0.2, 0.35),
    "black": ((0.03, 0.03, 0.03), 0.0, 0.55),
    "wood": ((0.62, 0.45, 0.27), 0.0, 0.65),
    "plain": ((0.7, 0.7, 0.7), 0.0, 0.5),
}


COVERING_KEYS = ("V98 |", "membrana", "Film", "film", "Flancos", "Dorso", "Intradós", "Cola horizontal",
                 "Cola vertical", "Pintura")
COVERING_FILL = (0.155, 0.008, 0.012, 1.0)  # linear ruby of the delivered finish's covering


def is_covering_material(material):
    return material is not None and any(key in material.name for key in COVERING_KEYS)


def is_covering(obj):
    return any(is_covering_material(slot.material) for slot in obj.material_slots)


def material_class(name):
    low = (name or "").lower()
    for keys, label in MATERIAL_CLASSES:
        if any(k in low for k in keys):
            return label
    return "plain"


def make_material(label):
    material = bpy.data.materials.new("MS_" + label)
    bsdf = material.node_tree.nodes["Principled BSDF"]
    colour, metallic, roughness = MATERIAL_LOOK[label]
    bsdf.inputs["Base Color"].default_value = (*colour, 1.0)
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Roughness"].default_value = roughness
    return material


def link(obj):
    bpy.context.scene.collection.objects.link(obj)
    return obj


def copy_evaluated(obj, depsgraph, name):
    mesh = bpy.data.meshes.new_from_object(obj.evaluated_get(depsgraph), preserve_all_data_layers=False,
                                           depsgraph=depsgraph)
    copy = bpy.data.objects.new(name, mesh)
    copy.matrix_world = obj.matrix_world.copy()
    return link(copy)


def join(objects, name):
    if len(objects) > 1:
        with bpy.context.temp_override(active_object=objects[0], object=objects[0],
                                       selected_objects=objects, selected_editable_objects=objects):
            bpy.ops.object.join()
    target = objects[0]
    target.name = name
    target.data.name = name
    # Bake the object transform into the mesh so later steps work in the root-local frame.
    target.data.transform(target.matrix_world)
    target.matrix_world = Matrix.Identity(4)
    return target


def apply_modifier(obj, depsgraph_getter):
    depsgraph = depsgraph_getter()
    mesh = bpy.data.meshes.new_from_object(obj.evaluated_get(depsgraph), depsgraph=depsgraph)
    old = obj.data
    obj.modifiers.clear()
    obj.data = mesh
    bpy.data.meshes.remove(old)


def triangles(obj):
    obj.data.calc_loop_triangles()
    return len(obj.data.loop_triangles)


def decimate(obj, target):
    count = triangles(obj)
    if count > target:
        modifier = obj.modifiers.new("decimate", "DECIMATE")
        modifier.decimate_type = "COLLAPSE"
        modifier.ratio = max(target / count, 0.0005)
        modifier.use_collapse_triangulate = True
        apply_modifier(obj, bpy.context.evaluated_depsgraph_get)
    return triangles(obj)


def drop_hidden_shells(obj):
    """Remove loose parts of a remeshed skin that no outside ray reaches (inner walls, voids)."""
    for other in bpy.context.view_layer.objects:
        other.select_set(False)
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    with bpy.context.temp_override(active_object=obj, object=obj, selected_objects=[obj],
                                   selected_editable_objects=[obj]):
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_all(action="SELECT")
        bpy.ops.mesh.separate(type="LOOSE")
        bpy.ops.object.mode_set(mode="OBJECT")
    base = obj.name  # obj itself may be a hidden shell and be removed below
    parts = [o for o in bpy.context.scene.objects if o.data is not None and o.type == "MESH"
             and (o == obj or o.name.startswith(base + "."))]
    depsgraph = bpy.context.evaluated_depsgraph_get()
    verts, tris, owner = gather(parts, depsgraph)
    hits = survey(verts, tris, owner, len(parts), directions=60, step=0.05)
    keep = [p for p, h in zip(parts, hits) if h > 0]
    names = [p.name for p in keep]
    for part, h in zip(parts, hits):
        if h == 0:
            bpy.data.objects.remove(part, do_unlink=True)
    first = base if base in names else names[0]
    keep.sort(key=lambda p: p.name != first)
    log("shells", base, len(parts), "kept", len(keep), "rss_mb", rss_mb())
    return join(keep, base)


# Interior parts that every master leaves floating (research/exploration/design_audit.py): the receiver antenna
# elements about 10 mm and the wing-lead sleeves 11-18 mm from any surface. They are moved into contact.
SNAP_INTERIOR = ("E10_Elemento_antena_01", "E10_Elemento_antena_02", "V51_Manga_Ala_Izq", "V51_Manga_Ala_Der",
                 "V51_Manga_Acelerador")
# MGS-17: the low-wing masters raise the receiver battery, its platform, strap and socket 64 mm above the high wing's,
# but leave the socket's pins and sleeves at the old height, inside the low wing's root rib
# (research/exploration/assembly_audit.py). Each follows its socket's height; a no-op where they already agree.
ALIGN_INTERIOR_HEIGHT = (("V50_Pines_PACK", "V50_Toma_PACK"), ("V50_Casquillos_PACK", "V50_Toma_PACK"))
ALIGN_TOLERANCE_M = 0.002
SNAP_REACH_M = 0.08
SNAP_LEAVE_M = 0.0001  # stop 0.1 mm short of the surface


def _world_points(obj, depsgraph, limit=1500):
    evaluated = obj.evaluated_get(depsgraph)
    mesh = evaluated.to_mesh()
    points = [obj.matrix_world @ v.co for v in mesh.vertices]
    polys = [tuple(p.vertices) for p in mesh.polygons]
    evaluated.to_mesh_clear()
    step = max(1, len(points) // limit)
    return points, polys, points[::step]


def snap_into_contact(obj, others):
    """Move obj along its shortest gap to the nearest visible part until it touches. Returns the move (units)."""
    from mathutils.bvhtree import BVHTree
    depsgraph = bpy.context.evaluated_depsgraph_get()
    _, _, samples = _world_points(obj, depsgraph)
    if not samples:
        return None
    reach = SNAP_REACH_M / UNIT_M
    lo = Vector([min(p[i] for p in samples) for i in range(3)])
    hi = Vector([max(p[i] for p in samples) for i in range(3)])
    best = (float("inf"), None, None)
    for other in others:
        if other == obj:
            continue
        corners = [other.matrix_world @ Vector(c) for c in other.bound_box]
        olo = Vector([min(p[i] for p in corners) for i in range(3)])
        ohi = Vector([max(p[i] for p in corners) for i in range(3)])
        if any(olo[i] > hi[i] + reach or ohi[i] < lo[i] - reach for i in range(3)):
            continue
        verts, polys, _ = _world_points(other, depsgraph, 10 ** 9)
        if not polys:
            continue
        tree = BVHTree.FromPolygons(verts, polys)
        for p in samples:
            hit = tree.find_nearest(p, best[0])
            if hit[0] is not None and hit[3] < best[0]:
                best = (hit[3], p, hit[0])
    if best[1] is None:
        return None
    gap = best[2] - best[1]
    move = gap * max(0.0, 1.0 - (SNAP_LEAVE_M / UNIT_M) / max(gap.length, 1e-12))
    obj.matrix_world = Matrix.Translation(move) @ obj.matrix_world
    return move


def apply_repairs(spec, interior=False):
    """MGS-16: fixes of the delivered design in the loaded master (never saved), shared by every derived output.

    drop: object-name prefixes removed from view (parts that do not belong in this airframe); to_underside: parts
    turned 180 degrees about the span axis and mirrored through the plane's mid-height, so they face the other way.
    interior=True also snaps the floating interior parts (SNAP_INTERIOR) into contact, applies `move` (prefixes,
    offset in metres in the root frame) and aligns ALIGN_INTERIOR_HEIGHT; the exterior Low tier has none of them.
    Returns a log of what changed."""
    repairs = spec.get("repairs") or {}
    changed = []
    for obj in list(bpy.data.objects):
        if obj.type == "MESH" and obj.name.startswith(tuple(repairs.get("drop", ()))) and obj.visible_get():
            obj.hide_set(True)
            changed.append(("dropped", obj.name))
    flip = [o for o in bpy.data.objects if o.name.startswith(tuple(repairs.get("to_underside", ())))]
    if flip:
        plane = [bpy.data.objects[n] for n in repairs["plane"]]
        zs = [(o.matrix_world @ Vector(c)).z for o in plane for c in o.bound_box]
        middle = (min(zs) + max(zs)) / 2
        flipped = set(o.name for o in flip)
        for obj in flip:
            if obj.parent is not None and obj.parent.name in flipped:
                continue  # children follow their parent
            world = obj.matrix_world.copy()
            corners = [world @ Vector(c) for c in obj.bound_box]
            centre = sum(corners, Vector()) / 8
            target = Vector((centre.x, centre.y, 2 * middle - centre.z))
            turn = Matrix.Translation(target) @ Matrix.Rotation(math.pi, 4, "Y") @ Matrix.Translation(-centre)
            obj.matrix_world = turn @ world
            changed.append(("to underside", obj.name))
    bpy.context.view_layer.update()
    if interior:
        scene = bpy.data.scenes["Scene"]
        shown = [o for o in scene.objects if o.type == "MESH" and o.visible_get() and ROOT_NAME in ancestors(o)]
        for name in SNAP_INTERIOR:
            obj = bpy.data.objects.get(name)
            if obj is None or not obj.visible_get():
                continue
            move = snap_into_contact(obj, shown)
            if move is not None and move.length > 0.0:
                changed.append(("snapped %.1f mm" % (move.length * UNIT_M * 1000), obj.name))
        for prefixes, offset_m in repairs.get("move", ()):  # interior parts drawn in the wrong place
            for obj in [o for o in bpy.data.objects if o.name.startswith(prefixes) and o.visible_get()]:
                if obj.parent is not None and obj.parent.name.startswith(prefixes):
                    continue
                obj.matrix_world = Matrix.Translation(Vector(offset_m) / UNIT_M) @ obj.matrix_world
                changed.append(("moved %s mm" % ", ".join("%.0f" % (v * 1000) for v in offset_m), obj.name))
        for name, reference in ALIGN_INTERIOR_HEIGHT:
            obj, ref = bpy.data.objects.get(name), bpy.data.objects.get(reference)
            if obj is None or ref is None or not obj.visible_get():
                continue

            def mid_z(o):
                zs = [(o.matrix_world @ Vector(c)).z for c in o.bound_box]
                return (min(zs) + max(zs)) / 2
            dz = mid_z(ref) - mid_z(obj)
            if abs(dz) * UNIT_M > ALIGN_TOLERANCE_M:
                obj.matrix_world = Matrix.Translation((0.0, 0.0, dz)) @ obj.matrix_world
                changed.append(("raised %.1f mm to its socket" % (dz * UNIT_M * 1000), obj.name))
        bpy.context.view_layer.update()
    return changed


def gear_shift(visible, datum_x):
    """MGS-16: model units the R168 legs move forward so they stand just behind the wing-root leading edge."""
    legs = [o for o in visible if o.name.startswith(R168_LEG)]
    if not legs:
        return 0.0
    xs = [(o.matrix_world @ Vector(c)).x for o in legs for c in o.bound_box]
    return (datum_x + R168_LEG_BEHIND_LE) - (min(xs) + max(xs)) / 2


def control_pivot(root, empty_name, prop):
    """`root` is the object holding the driving property (the aircraft root, or the biplane's upper-wing holder)."""
    """Drive the master's own control property and recover the pivot axis and point (root-local)."""
    empty = bpy.data.objects[empty_name]
    scene = bpy.context.scene

    def settle(value):
        root[prop] = value
        root.update_tag()
        scene.frame_set(scene.frame_current)
        bpy.context.view_layer.update()
        return empty.matrix_world.copy()

    original = root[prop]
    rest = settle(0.0)
    moved = settle(10.0)
    settle(original)
    delta = (moved.to_3x3() @ rest.to_3x3().inverted()).to_quaternion()
    axis, angle = delta.axis, delta.angle
    if angle > math.pi:
        angle = 2 * math.pi - angle
        axis = -axis
    if abs(math.degrees(angle) - 10.0) > 0.05:
        raise SystemExit(f"{empty_name}: driving {prop} by 10 turned the pivot {math.degrees(angle):.4f} deg")
    return Vector(rest.translation), Vector(axis).normalized()


def crank_axis():
    """The crankshaft's own animation gives the propeller axis (root-local)."""
    crank = bpy.data.objects["GP123_Ciguenal"]
    scene = bpy.context.scene
    scene.frame_set(1)
    a = crank.matrix_world.copy()
    scene.frame_set(7)
    b = crank.matrix_world.copy()
    scene.frame_set(1)
    delta = (b.to_3x3() @ a.to_3x3().inverted()).to_quaternion()
    if delta.angle < math.radians(5):
        raise SystemExit("crankshaft action did not turn between frames 1 and 7")
    return Vector(delta.axis).normalized(), Vector(a.translation)


def main():
    global WING_BANDS, UPPER_PREFIX
    out = arg("--out")
    if not out:
        raise SystemExit("--out is required")
    os.makedirs(out, exist_ok=True)
    variant = arg("--variant", "high_wing")
    spec = VARIANTS[variant]
    master = bpy.data.filepath
    master_sha256 = file_sha256(master)
    if master_sha256 != spec["sha256"]:
        raise SystemExit("unpinned master for %s: %s" % (variant, master))
    UPPER_PREFIX = spec.get("upper_prefix", "")
    if UPPER_PREFIX:
        for name, (prop, kind) in list(CONTROLS.items()):
            if name.startswith(("CTRL_Aleron", "CTRL_Flap")):
                CONTROLS[UPPER_PREFIX + name] = (prop, kind)
    stem = spec["catalog_id"] + "-low"
    scene = bpy.data.scenes["Scene"]
    if bpy.context.scene != scene:
        raise SystemExit("expected the master to open on its main scene, got " + bpy.context.scene.name)
    root = bpy.data.objects[ROOT_NAME]
    attitude = float(root.get("actitud_suelo_grados", 0.0))
    root.matrix_world = Matrix.Identity(4)
    bpy.context.view_layer.update()
    log("root reset; ground attitude", attitude)
    log("repairs", apply_repairs(spec))

    def under_root(o):
        return ROOT_NAME in ancestors(o)

    visible = sorted((o for o in scene.objects if o.type == "MESH" and o.visible_get() and under_root(o)),
                     key=lambda o: o.name)
    depsgraph = bpy.context.evaluated_depsgraph_get()
    verts, tris, owner = gather(visible, depsgraph)
    log("gathered", len(visible), "objects", len(tris), "triangles")
    if spec["wing_rule"] == "band":
        # Wing parts lie within the main planes' boxes (padded for hardware and film); the fuselage is narrower.
        WING_BANDS = []
        for prefix in ("", UPPER_PREFIX) if UPPER_PREFIX else ("",):
            plane = [o for o in visible if o.name in [prefix + n for n in spec["wing_objects"]]]
            pv, _, _ = gather(plane, depsgraph)
            lo, hi = pv.min(0), pv.max(0)
            WING_BANDS.append(((lo[0] - 0.15, lo[1], lo[2] - 0.12), (hi[0] + 0.15, hi[1], hi[2] + 0.12)))
        log("wing bands", WING_BANDS)
    hits = survey(verts, tris, owner, len(visible))
    log("survey done")

    groups = collections.defaultdict(list)
    export_map = []
    for index, obj in enumerate(visible):
        mask = owner == index
        if not mask.any():
            continue
        points = verts[np.unique(tris[mask])]
        centre = Vector(points.mean(0))
        group = classify(obj, centre)
        keep = hits[index] >= MIN_HITS or (group in ("propeller", "spinner", "wheel_left", "wheel_right", "tailwheel")
                                           and hits[index] > 0)
        export_map.append({"source": obj.name, "group": group, "hits": int(hits[index]),
                           "source_triangles": int(mask.sum()), "low": bool(keep)})
        for pivot in CONTROLS:
            if pivot in ancestors(obj) and group.split("_")[0] in ("aileron", "flap", "elevator", "rudder"):
                PIVOT_GROUPS.setdefault(pivot, collections.Counter())[group] += 1
        if keep:
            groups[group].append(obj)
    log("groups", {g: len(v) for g, v in groups.items()})
    for group in sorted(groups):
        sizes = []
        for obj in groups[group]:
            index = visible.index(obj)
            pts = verts[np.unique(tris[owner == index])]
            sizes.append((float(np.linalg.norm(pts.max(0) - pts.min(0))), obj.name, int((owner == index).sum())))
        sizes.sort(reverse=True)
        log("extent", group, [(round(d, 3), n, t) for d, n, t in sizes[:6]])
    if arg("--diagnose"):
        raise SystemExit(0)

    # Datum D0: wing-root leading edge on the centreline, at the leading-edge height.
    wing = [o for o in visible if o.name in ("Ala_fija_Der", "Ala_fija_Izq")]
    wv, _, _ = gather(wing, depsgraph)
    root_band = wv[np.abs(wv[:, 1]) < 0.6]
    le_x = float(root_band[:, 0].min())
    le_z = float(root_band[root_band[:, 0] < le_x + 0.004][:, 2].mean())
    datum_master = Vector((le_x, 0.0, le_z))

    # Pivots, thrust axis and wheels, measured on the master before anything is removed.
    pivots = {}
    for name, (prop, kind) in CONTROLS.items():
        if UPPER_PREFIX and name.startswith(UPPER_PREFIX):
            # The upper wing's surfaces follow their own holder: property "Aleron_Der" for "BIP · CTRL_Aleron_Der".
            holder = bpy.data.objects[spec["upper_driver"]]
            point, axis = control_pivot(holder, name, name[len(UPPER_PREFIX) + len("CTRL_"):])
        else:
            point, axis = control_pivot(root, name, prop)
        pivots[name] = (point, axis, kind)
    thrust_axis, crank_point = crank_axis()
    if thrust_axis.x > 0:
        thrust_axis = -thrust_axis  # point forward (master nose is -X)

    def bounds(objs):
        v, _, _ = gather(objs, bpy.context.evaluated_depsgraph_get())
        return v.min(0), v.max(0), v

    prop_low, prop_high, prop_verts = bounds([o for o in groups["propeller"] if o.name.startswith("V59_Helice")])
    prop_centre = Vector((prop_low + prop_high) / 2)
    # Project the blade centre on the crank axis for the hub point.
    hub = crank_point + thrust_axis * (prop_centre - crank_point).dot(thrust_axis)
    radial = prop_verts - np.array(hub)
    radial -= np.outer(radial @ np.array(thrust_axis), np.array(thrust_axis))
    prop_diameter_m = float(np.linalg.norm(radial, axis=1).max()) * 2 * UNIT_M
    wheels = {}
    for key, names in (("wheel_left", None), ("wheel_right", None), ("tailwheel", ("Rueda_cola", "Rueda_cola_Llanta"))):
        objs = [o for o in groups[key] if (names is None and o.name.startswith(("Rueda_principal",) + R168_WHEEL))
                or (names and o.name in names)]
        low, high, _ = bounds(objs)
        wheels[key] = (Vector((low + high) / 2), float(max(high[0] - low[0], high[2] - low[2]) / 2))
    global GEAR_SHIFT_X, GEAR_RAISE_M, GEAR_RAKE_X
    GEAR_RAISE_M = spec.get("gear_raise_m", GEAR_RAISE_M)
    GEAR_RAKE_X = -spec.get("gear_rake_m", 0.0) / UNIT_M
    if spec.get("gear") == "r168":
        # The drawn legs put the wheels about 60 mm behind the CG: the taildragger would nose over at rest.
        # Move both legs forward to stand just behind the wing-root leading edge (an installation change).
        legs = [o for o in groups["gear"] if o.name.startswith(R168_LEG)]
        if not legs:
            raise SystemExit("R168 main gear legs not found among the exterior gear parts")
        low, high, _ = bounds(legs)
        gear_mount_z = float(high[2])
        GEAR_SHIFT_X = (datum_master.x + R168_LEG_BEHIND_LE) - float((low[0] + high[0]) / 2)
        log("R168 legs moved forward by", GEAR_SHIFT_X * UNIT_M, "m")
    else:
        strap = [o for o in groups["gear"] if o.name.startswith("V45_M_Fleje")]
        gear_mount_z = float(bounds(strap)[1][2]) if strap else None
        if gear_mount_z is None:
            raise SystemExit("main gear strap V45_M_Fleje_* not found among the exterior gear parts")
    drop = GEAR_RAISE_M / UNIT_M
    for key in ("wheel_left", "wheel_right"):
        centre, radius = wheels[key]
        wheels[key] = (centre + Vector((GEAR_SHIFT_X + GEAR_RAKE_X, 0.0, -drop)), radius)
    log("measured pivots, thrust, wheels")

    # Build the Low-tier meshes.
    built = {}
    only = arg("--only")
    for group in sorted(groups):
        if only and group not in only.split(","):
            continue
        copies = [copy_evaluated(o, bpy.context.evaluated_depsgraph_get(), f"{group}__{i}")
                  for i, o in enumerate(groups[group])]
        joined = join(copies, "low_" + group)
        if group in SKIN_GROUPS:
            joined.data.materials.clear()
            # Keep the unthickened skin as the surface to project the remesh back onto.
            surface = bpy.data.objects.new(joined.name + "__surface", joined.data.copy())
            link(surface)
            # Covering, sheeting and plates are open sheets; give them thickness so the
            # voxel remesh sees closed volumes instead of discarding open surfaces.
            solid = joined.modifiers.new("solidify", "SOLIDIFY")
            solid.thickness = SHEET
            solid.offset = 0.0
            # Even thickness throws long spikes from acute or degenerate faces (12 M remeshed
            # triangles on the fuselage); plain thickness with clamping stays inside the part.
            solid.use_even_offset = False
            solid.thickness_clamp = 1.0
            remesh = joined.modifiers.new("remesh", "REMESH")
            remesh.mode = "VOXEL"
            remesh.voxel_size = VOXEL
            remesh.adaptivity = 0.0
            log("remesh start", group, triangles(joined), "rss_mb", rss_mb())
            apply_modifier(joined, bpy.context.evaluated_depsgraph_get)
            remeshed = triangles(joined)
            log("remesh done", group, remeshed, "rss_mb", rss_mb())
            joined = drop_hidden_shells(joined)
            # Voxels approximate gently curved covering with small terraces that catch the light as streaks.
            # Projecting every vertex onto the nearest original surface removes them and keeps the shape.
            wrap = joined.modifiers.new("project", "SHRINKWRAP")
            wrap.wrap_method = "NEAREST_SURFACEPOINT"
            wrap.target = surface
            apply_modifier(joined, bpy.context.evaluated_depsgraph_get)
            bpy.data.objects.remove(surface, do_unlink=True)
            log("remeshed", group, remeshed, "kept", triangles(joined))
        target = spec.get("wing_target", TARGETS[group]) if group in ("wing_left", "wing_right") else TARGETS[group]
        count = decimate(joined, target)
        modify_installation(group, joined, hub, thrust_axis, prop_diameter_m, gear_mount_z, wheels)
        built[group] = joined
        log("built", group, count)

    if only:
        raise SystemExit(0)
    # Materials: one baked atlas for the airframe skin; classed materials for the mechanisms.
    atlas = bpy.data.images.new("MegaStickLowAtlas", ATLAS, ATLAS, alpha=False)
    # Texels no ray reaches keep the covering's colour instead of black.
    atlas.pixels.foreach_set(np.tile(np.array(COVERING_FILL, np.float32), ATLAS * ATLAS))
    skin = bpy.data.materials.new("MS_skin")
    nodes = skin.node_tree.nodes
    texture = nodes.new("ShaderNodeTexImage")
    texture.image = atlas
    nodes.active = texture
    bsdf = nodes["Principled BSDF"]
    skin.node_tree.links.new(texture.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 0.55
    skin_objects = [built[g] for g in SKIN_GROUPS if g in built]
    for obj in skin_objects:
        obj.data.materials.append(skin)
        obj.data.uv_layers.new(name="UVMap")
        for other in bpy.context.view_layer.objects:
            other.select_set(False)
        obj.select_set(True)
        bpy.context.view_layer.objects.active = obj
        with bpy.context.temp_override(active_object=obj, object=obj, selected_objects=[obj],
                                       selected_editable_objects=[obj]):
            bpy.ops.object.mode_set(mode="EDIT")
            bpy.ops.mesh.select_all(action="SELECT")
            bpy.ops.uv.smart_project(angle_limit=math.radians(80), island_margin=0.004)
            bpy.ops.object.mode_set(mode="OBJECT")
    for obj in bpy.context.scene.objects:
        obj.select_set(obj in skin_objects)
    bpy.context.view_layer.objects.active = skin_objects[0]
    with bpy.context.temp_override(active_object=skin_objects[0], object=skin_objects[0],
                                   selected_objects=skin_objects, selected_editable_objects=skin_objects,
                                   objects_in_edit_mode=skin_objects):
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_all(action="SELECT")
        bpy.ops.uv.select_all(action="SELECT")
        bpy.ops.uv.pack_islands(margin=0.003, rotate=True)
        bpy.ops.object.mode_set(mode="OBJECT")
    log("unwrapped and packed")

    scene.render.engine = "CYCLES"
    preferences = bpy.context.preferences.addons["cycles"].preferences
    for device_type in ("OPTIX", "CUDA"):
        try:
            preferences.compute_device_type = device_type
            preferences.get_devices()
            if any(d.type == device_type for d in preferences.devices):
                break
        except TypeError:
            continue
    for device in preferences.devices:
        device.use = device.type != "CPU"
    scene.cycles.device = "GPU" if any(d.use for d in preferences.devices) else "CPU"
    log("bake device", scene.cycles.device, preferences.compute_device_type,
        [d.name for d in preferences.devices if d.use])
    scene.cycles.samples = 4
    scene.render.bake.margin = 12
    for group in SKIN_GROUPS:
        if group not in built:
            continue
        target = built[group]
        # An opaque skin shows the covering only. The delivered finish is translucent and lets the bake reach
        # spars, ribs and hardware below it, which printed white streaks along the span.
        sources = [o for o in groups[group] if is_covering(o)] or groups[group]
        log("bake sources", group, len(sources), "of", len(groups[group]))
        for obj in bpy.context.scene.objects:
            obj.select_set(False)
        for obj in sources:
            obj.hide_select = False
            obj.select_set(True)
        target.select_set(True)
        bpy.context.view_layer.objects.active = target
        bpy.ops.object.bake(type="DIFFUSE", pass_filter={"COLOR"}, use_selected_to_active=True,
                            cage_extrusion=0.04, max_ray_distance=0.12, margin=12, use_clear=False,
                            target="IMAGE_TEXTURES")
        log("baked", group, "on", scene.cycles.device)
    atlas_path = os.path.join(out, stem + "-atlas.png")
    atlas.filepath_raw = atlas_path
    atlas.file_format = "PNG"
    atlas.save()

    classed = {}
    for group, obj in built.items():
        if group in SKIN_GROUPS:
            continue
        mesh = obj.data
        labels = [material_class(m.name if m else "") for m in mesh.materials]
        if group == "propeller":
            labels = ["carbon" for _ in labels]  # the delivered finish shows black carbon blades
        if group == "spinner":
            labels = ["metal" for _ in labels]
        mesh.materials.clear()
        order = sorted(set(labels)) or ["plain"]
        for label in order:
            if label not in classed:
                classed[label] = make_material(label)
            mesh.materials.append(classed[label])
        remap = np.array([order.index(lab) for lab in labels] or [0], np.int64)
        indices = np.empty(len(mesh.polygons), np.int64)
        mesh.polygons.foreach_get("material_index", indices)
        indices = remap[np.clip(indices, 0, len(remap) - 1)]
        mesh.polygons.foreach_set("material_index", indices)
    log("materials", sorted(classed))

    # Remove the master's own objects so only the derived model remains.
    keep = set(built.values())
    for obj in list(bpy.data.objects):
        if obj not in keep:
            bpy.data.objects.remove(obj, do_unlink=True)

    # Master root-local -> game frame: rotate, scale to metres, move datum to origin.
    to_game = Matrix.Translation(-(AXES @ datum_master) * UNIT_M) @ Matrix.Scale(UNIT_M, 4) @ AXES.to_4x4()

    def game_point(p):
        return to_game @ Vector(p)

    def game_dir(d):
        return (AXES @ Vector(d)).normalized()

    for obj in built.values():
        obj.data.transform(to_game)
        obj.data.shade_smooth()
        obj.data.set_sharp_from_angle(angle=math.radians(40))

    def empty(name, position, x_axis=None, section="core", parent=None):
        node = bpy.data.objects.new(name, None)
        link(node)
        if x_axis is None:
            basis = Matrix.Identity(3)
        else:
            x = x_axis.normalized()
            up = Vector((0.0, 0.0, 1.0)) if abs(x.z) < 0.9 else Vector((0.0, 1.0, 0.0))
            y = (up - x * up.dot(x)).normalized()
            basis = Matrix((x, y, x.cross(y))).transposed()
        node.matrix_world = Matrix.Translation(position) @ basis.to_4x4()
        node["openrc_section"] = section
        node["articulation"] = True
        if parent is not None:
            node.parent = parent
            node.matrix_parent_inverse = parent.matrix_world.inverted()
        return node

    def adopt(child, parent):
        child.parent = parent
        child.matrix_parent_inverse = parent.matrix_world.inverted()

    model = bpy.data.objects.new("MegaStick", None)
    link(model)
    hinge_names = {"aileron": "aileron_{side}_hinge", "flap": "flap_{side}_hinge",
                   "elevator": "elevator_hinge", "rudder": "rudder_hinge"}
    upper_hinges = {"aileron": "aileron_upper_{side}_hinge", "flap": "flap_upper_{side}_hinge"}
    nodes_out = {}
    for empty_name, (point, axis, kind) in pivots.items():
        counts = PIVOT_GROUPS.get(empty_name)
        if not counts or len(counts) != 1:
            raise SystemExit(f"{empty_name} drives {dict(counts or {})}; expected exactly one surface group")
        group = next(iter(counts))
        obj = built.get(group)
        if obj is None:
            continue
        centre = sum((v.co for v in obj.data.vertices), Vector()) / max(1, len(obj.data.vertices))
        g_point = game_point(point)
        g_axis = game_dir(axis)
        # Put the node where the hinge line passes the surface's middle.
        g_point = g_point + g_axis * (centre - g_point).dot(g_axis)
        arm = centre - g_point
        arm -= g_axis * arm.dot(g_axis)
        motion = g_axis.cross(arm)  # surface motion for a positive turn about +X
        sense = motion.x if kind == "rudder" else motion.z
        positive = {"aileron": "trailing edge up", "elevator": "trailing edge up",
                    "rudder": "trailing edge right", "flap": "trailing edge down"}[kind]
        want = -1.0 if kind == "flap" else 1.0
        if sense * want < 0:
            g_axis = -g_axis
        name = (upper_hinges if "_upper_" in group else hinge_names)[kind].format(side=group.split("_")[-1])
        node = empty(name, g_point, g_axis, SECTIONS[group], model)
        adopt(obj, node)
        nodes_out[name] = {"group": group, "source_pivot": empty_name, "kind": kind, "positive": positive}

    g_hub = game_point(hub)
    g_thrust = game_dir(thrust_axis)
    thrust = empty("thrust_frame", g_hub, g_thrust, "core", model)
    spin = empty("propeller_spin", g_hub, g_thrust, "propeller", thrust)
    for group in ("propeller", "spinner"):
        if group in built:
            adopt(built[group], spin)
    for key, node_name in (("wheel_left", "wheel_left_axle"), ("wheel_right", "wheel_right_axle"),
                           ("tailwheel", "tailwheel_axle")):
        centre, _ = wheels[key]
        axle = empty(node_name, game_point(centre), None, "gear", model)
        if key in built:
            adopt(built[key], axle)
    for group, obj in built.items():
        obj.name = "mesh_" + group
        obj.data.name = "mesh_" + group
        obj["openrc_section"] = SECTIONS[group]
        if obj.parent is None:
            adopt(obj, model)

    glb = os.path.join(out, stem + ".glb")
    bpy.ops.export_scene.gltf(filepath=glb, export_format="GLB", use_selection=False, export_extras=True,
                              export_yup=True, export_apply=True, export_animations=False, export_cameras=False,
                              export_lights=False, export_image_format="JPEG", export_jpeg_quality=90,
                              export_texcoords=True, export_normals=True)
    totals = {g: triangles(o) for g, o in built.items()}
    report = {
        "schema": "openrc-mega-stick-derive-low v1",
        "generator": GENERATOR,
        "variant": variant,
        "master_file": spec["file"],
        "master_sha256": master_sha256,
        "blender": bpy.app.version_string,
        "ground_attitude_deg": attitude,
        "unit_m": UNIT_M,
        "datum_master_units": list(datum_master),
        "datum_definition": "wing-root leading edge on the centreline, at the leading-edge height",
        "survey": {"directions": SURVEY_DIRECTIONS, "step_units": SURVEY_STEP, "min_hits": MIN_HITS},
        "voxel_units": VOXEL,
        "triangles": totals,
        "triangles_total": sum(totals.values()),
        "materials": ["MS_skin"] + sorted("MS_" + k for k in classed),
        "atlas": {"size": ATLAS, "file": os.path.basename(atlas_path)},
        "hinges": nodes_out,
        "propeller_diameter_m_drawn": prop_diameter_m,
        "propeller_diameter_m": PROPELLER_DIAMETER_M,
        "gear_raise_m": GEAR_RAISE_M,
        "gear_shift_forward_m": -GEAR_SHIFT_X * UNIT_M,
        "gear_rake_forward_m": -GEAR_RAKE_X * UNIT_M,
        "gear": spec.get("gear", "strap"),
        "installation": "MGS-D3 2026-12-17: GP123 with a 26x12 three-blade propeller, main gear raised %.0f mm"
                        % (GEAR_RAISE_M * 1000) + (", legs raked %.0f mm forward" % (-GEAR_RAKE_X * UNIT_M * 1000)
                                                   if GEAR_RAKE_X else ""),
        "wheel_radius_m": {k: r * UNIT_M for k, (_, r) in wheels.items()},
        "glb_sha256": file_sha256(glb),
        "export_map": export_map,
    }
    data = split_tailwheel.finish(pathlib.Path(glb), report)
    pathlib.Path(glb).write_bytes(data)
    with open(os.path.join(out, "derive-low-report.json"), "w", encoding="utf-8", newline="\n") as handle:
        json.dump(report, handle, ensure_ascii=False, indent=1)
        handle.write("\n")
    log("DERIVE_LOW_DONE", report["triangles_total"], report["glb_sha256"])


PIVOT_GROUPS = {}
WING_BANDS = None  # set per variant in main(); None keeps the high-wing rule
UPPER_PREFIX = ""  # the biplane's upper-wing name prefix
GEAR_SHIFT_X = 0.0  # model units the main gear moves forward (the low wings' R168 legs)
GEAR_RAKE_X = 0.0  # model units the raked R168 legs move the axle (negative = forward)
T0 = time.time()
if __name__ == "__main__":
    main()
