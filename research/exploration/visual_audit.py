"""MGS-17: visual audit renders of a Mega Stick master (runs inside Blender on the GPU host).

    blender -b --factory-startup --disable-autoexec <master>.blend \\
        --python research/exploration/visual_audit.py -- --variant <key> --out <dir> [--repaired] [--additions] [--samples N]

Renders close-ups of the areas a builder inspects: the engine installation from ahead and below, the tank and
radio bays with the covering and hatch hidden, the wing root, the aileron and flap linkages from below, the tail
linkages, the tail wheel and the main gear, plus two whole-aircraft views. Each shot frames the union of its
anchor parts (source names) with a margin, from a fixed direction, Cycles on the GPU when one is present.
Writes <dir>/<variant>_<shot>.png. The master is never saved.
"""
from __future__ import annotations

import math
import os
import re
import sys

import bpy
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(HERE, "..", "mega-stick"))
import derive_low as D  # noqa: E402
from design_audit import arg  # noqa: E402

WIDTH, HEIGHT = 1280, 800
# name, anchors (source-name prefixes or substrings), direction from the target (root frame: +X aft, +Y pilot's
# left, +Z up), hide the covering, hide these name substrings, margin
SHOTS = (
    ("aircraft_front", ("",), (-1.0, -0.8, 0.55), False, (), 1.05),
    ("aircraft_rear", ("",), (1.0, 0.7, 0.6), False, (), 1.05),
    ("engine_front", ("GP123_", "Mamparo_frontal"), (-1.0, -0.6, 0.35), False, (), 1.15),
    ("engine_below", ("GP123_", "Mamparo_frontal"), (-0.6, -0.5, -0.8), False, (), 1.15),
    ("exhaust", ("GP123_Junta_Escape", "V266", "GP123_Tornillo_Escape"), (-0.7, -0.7, -0.45), False, (), 1.6),
    ("nose_bay_top", ("V29_Tanque", "Mamparo_frontal", "Tapa_delantera"), (0.2, -0.3, 1.0), True,
     ("Tapa_delantera", "Techo_translucido"), 1.6),
    ("radio_bay_top", ("F05_Bandeja_radio", "V08_Caja_servo", "E10_Pack_RX"), (0.3, -0.3, 1.0), True,
     ("Tapa_", "Techo_translucido"), 1.5),
    ("wing_root", ("Costilla_fija_Der_01", "Costilla_fija_Izq_01", "Perno_ala_central"), (-0.6, -0.5, 0.8), True, (), 1.4),
    ("aileron_linkage_below", ("A09_Inserto_horn_Aleron_Der", "V30_Aleron_Der"), (0.3, 0.2, -1.0), False, (), 2.2),
    ("flap_linkage_below", ("A09_Inserto_horn_Flap_Der", "V30_Flap_Der"), (0.3, -0.2, -1.0), False, (), 2.2),
    ("tail_linkages", ("Horn_elevador", "Horn_Timon", "Estabilizador", "Deriva"), (1.0, -0.8, 0.5), False, (), 1.2),
    ("tail_wheel", ("Alambre_rueda_cola", "Rueda_cola"), (0.4, -1.0, 0.2), False, (), 2.5),
    ("main_gear", ("V45_M_Fleje", "Rueda_principal"), (-1.0, -0.4, -0.15), False, (), 1.25),
    # Orbit of the whole aircraft, covered and bare (MGS-17 visual pass).
    ("o_front", ("",), (-1.0, 0.0, 0.12), False, (), 1.02),
    ("o_rear", ("",), (1.0, 0.0, 0.12), False, (), 1.02),
    ("o_left", ("",), (0.0, -1.0, 0.08), False, (), 1.02),
    ("o_right", ("",), (0.0, 1.0, 0.08), False, (), 1.02),
    ("o_top", ("",), (0.01, 0.0, 1.0), False, (), 1.02),
    ("o_bottom", ("",), (0.01, 0.0, -1.0), False, (), 1.02),
    ("o_front_quarter", ("",), (-1.0, -1.0, 0.5), False, (), 1.02),
    ("o_rear_quarter", ("",), (1.0, 1.0, 0.5), False, (), 1.02),
    ("b_top", ("",), (0.01, 0.0, 1.0), True, (), 1.02),
    ("b_bottom", ("",), (0.01, 0.0, -1.0), True, (), 1.02),
    ("b_left", ("",), (0.0, -1.0, 0.08), True, (), 1.02),
    ("b_front_quarter", ("",), (-1.0, -1.0, 0.6), True, (), 1.02),
    ("fuse_bare", ("Mamparo_frontal", "Horn_Timon"), (-0.4, -1.0, 0.6), True, ("Costilla_", "Ala_", "Larguero",
     "P24_", "P23_", "P25_", "Liston_", "Chapa_tubo"), 1.1),
    ("wing_tip", ("Costilla_fija_Der_12", "Costilla_fija_Der_11"), (-0.5, -0.6, 0.8), True, (), 2.6),
    ("aileron_hinges", ("Bloque_bisagra_Aleron_Der",), (0.8, -0.4, 0.6), True, (), 1.3),
    ("aileron_truss", ("Costilla_Aleron_Der", "Liston_frontal_Aleron_Der"), (0.35, -0.15, 1.0), True, (), 1.1),
    ("flap_truss", ("Costilla_Flap_Der", "Liston_frontal_Flap_Der"), (0.35, -0.15, 1.0), True, (), 1.1),
    ("elevator_truss", ("V201_Elevador_Der", "V32_Madera_Elevador_Der"), (0.35, -0.15, 1.0), True, (), 1.1),
    ("servo_hatch_below", ("V30_Aleron_Der",), (0.05, 0.0, -1.0), False, (), 1.8),
    ("canopy_hatch", ("V32_F_Techo_translucido", "Tapa_delantera"), (-0.6, -0.7, 0.6), False, (), 1.3),
    ("stab_joint", ("Estabilizador", "Deriva"), (0.8, -0.9, 0.6), True, (), 1.15),
    ("biplane_cabane", ("BIP · Cabaña",), (-0.8, -1.0, 0.3), False, (), 1.3),
    ("biplane_interplane", ("BIP · Interplano",), (-0.5, -1.0, 0.2), False, (), 1.5),
    ("retracts", ("R168 · ",), (-0.8, -1.0, -0.2), False, (), 1.2),
    # ("*",): only the anchor parts render (internal assemblies the structure would hide).
    ("firewall_mount_iso", ("Mamparo_frontal", "V12_", "GP123_Brida_Montaje"), (-0.3, -0.9, 0.4), False, ("*",), 1.2),
    ("fuel_iso", ("V29_",), (0.3, -0.8, 0.6), False, ("*",), 1.15),
    ("radio_iso", ("E10_", "V50_", "V51_", "F05_Bandeja", "V08_"), (0.2, -0.8, 0.9), False, ("*",), 1.1),
    ("retracts_iso", ("R168 · ",), (-0.6, -1.0, 0.3), False, ("*",), 1.15),
    ("upper_module", ("BIP · Módulo auxiliar", "BIP · Conector módulo"), (0.5, -0.6, 0.8), False, ("*",), 1.3),
    ("upper_module_below", ("BIP · Módulo auxiliar", "BIP · Conector módulo"), (0.3, -0.5, -0.9), False, ("*",), 1.3),
)


def anchor_parts(objects, anchors):
    return [o for o in objects if any(o.name.startswith(a) or a in o.name or a in D.ancestors(o) for a in anchors)]


def anchors_box(objects, anchors):
    chosen = anchor_parts(objects, anchors)
    points = [o.matrix_world @ Vector(c) for o in chosen for c in o.bound_box]
    if not points:
        return None
    lo = Vector([min(p[i] for p in points) for i in range(3)])
    hi = Vector([max(p[i] for p in points) for i in range(3)])
    return lo, hi


def setup(scene, samples):
    scene.render.engine = "CYCLES"
    prefs = bpy.context.preferences.addons["cycles"].preferences
    for kind in ("OPTIX", "CUDA", "HIP", "METAL", "NONE"):
        try:
            prefs.compute_device_type = kind
            prefs.get_devices()
            if kind == "NONE" or any(d.type == kind for d in prefs.devices):
                break
        except TypeError:
            continue
    for device in prefs.devices:
        device.use = True
    scene.cycles.device = "GPU" if prefs.compute_device_type != "NONE" else "CPU"
    scene.cycles.samples = samples
    scene.cycles.use_denoising = True
    scene.render.resolution_x, scene.render.resolution_y = WIDTH, HEIGHT
    scene.render.resolution_percentage = 100
    scene.render.film_transparent = False
    scene.render.image_settings.file_format = "PNG"
    scene.view_settings.view_transform = "AgX"
    world = bpy.data.worlds.new("audit")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (0.55, 0.6, 0.68, 1.0)
    world.node_tree.nodes["Background"].inputs[1].default_value = 0.9
    scene.world = world
    sun = bpy.data.objects.new("audit_sun", bpy.data.lights.new("audit_sun", "SUN"))
    sun.data.energy = 3.5
    sun.data.angle = math.radians(6)
    sun.rotation_euler = (math.radians(40), math.radians(10), math.radians(-60))
    scene.collection.objects.link(sun)
    camera = bpy.data.objects.new("audit_camera", bpy.data.cameras.new("audit_camera"))
    camera.data.lens = 50
    camera.data.clip_start = 0.001
    scene.collection.objects.link(camera)
    scene.camera = camera
    return camera


def main():
    variant = arg("--variant", "high_wing")
    out = arg("--out")
    samples = int(arg("--samples", "48"))
    spec = D.VARIANTS[variant]
    if D.file_sha256(bpy.data.filepath) != spec["sha256"]:
        raise SystemExit("unpinned master for " + variant)
    os.makedirs(out, exist_ok=True)
    root = bpy.data.objects[D.ROOT_NAME]
    root.matrix_world = Matrix.Identity(4)
    bpy.context.view_layer.update()
    if arg("--repaired"):
        D.apply_repairs(spec, interior=True)
    if arg("--additions"):  # the exploration pack's generated parts (D-tube sheeting, control-surface trusses)
        import airframe_additions
        scene_ = bpy.data.scenes["Scene"]
        for step in (lambda: airframe_additions.d_tube(scene_, root, D.UNIT_M), lambda: airframe_additions.control_trusses(D.UNIT_M)):
            try:
                print("VISUAL_AUDIT additions", step()[1])
            except Exception as error:
                print("VISUAL_AUDIT additions failed:", error)
    scene = bpy.data.scenes["Scene"]
    camera = setup(scene, samples)
    # Bare views: film becomes fully transparent, so closed control-surface skins and filmed faces reveal the structure.
    bare_wood = bpy.data.materials.new("audit_no_film")
    bare_wood.use_nodes = True
    nodes, links = bare_wood.node_tree.nodes, bare_wood.node_tree.links
    nodes.clear()
    output = nodes.new("ShaderNodeOutputMaterial")
    links.new(nodes.new("ShaderNodeBsdfTransparent").outputs[0], output.inputs[0])
    shown = [o for o in scene.objects if o.type == "MESH" and o.visible_get() and D.ROOT_NAME in D.ancestors(o)]
    # Only the aircraft renders: the scene's floor, stands and helpers would block the low views.
    keep = set(shown)
    for o in scene.objects:
        if o.type in ("MESH", "CURVE", "SURFACE", "META", "FONT", "VOLUME", "GPENCIL") and o not in keep:
            if o.animation_data is not None:  # a render-visibility driver would show a part the repairs dropped
                for curve in [c for c in o.animation_data.drivers if c.data_path == "hide_render"]:
                    o.animation_data.drivers.remove(curve)
            o.hide_render = True
    # Pure film objects (every slot film, or the wing covering by name) hide in bare views; others swap their film.
    covering = [o for o in shown if re.search(r"(^|· )Ala_fija_(Der|Izq)$", o.name) or (o.material_slots and all(
        D.is_covering_material(slot.material) for slot in o.material_slots))]
    only = arg("--shots")
    for name, anchors, direction, bare, hide, margin in SHOTS:
        if only and name not in only.split(","):
            continue
        box = anchors_box(shown, anchors if anchors != ("AVION_ULTRA_STICK",) else ("",))
        if box is None:
            print("VISUAL_AUDIT skipped", name)
            continue
        swapped = []
        if bare:  # film is also a material on structural parts (plywood sides) and closed surface skins
            for o in shown:
                for slot in o.material_slots:
                    if D.is_covering_material(slot.material):
                        swapped.append((slot, slot.material))
                        slot.material = bare_wood
        if hide == ("*",):
            chosen = set(anchor_parts(shown, anchors))
            hidden = [o for o in shown if o not in chosen]
        else:
            hidden = [o for o in shown if (bare and o in covering) or any(h in o.name for h in hide)]
        for o in hidden:
            o.hide_render = True
        lo, hi = box
        centre = (lo + hi) / 2
        view = Vector(direction).normalized()
        camera.rotation_euler = (-view).to_track_quat("-Z", "Y").to_euler()
        # Fit the box's corners as the camera sees them (perspective): distance from each corner's offset.
        basis = camera.rotation_euler.to_matrix()
        right, up = basis @ Vector((1, 0, 0)), basis @ Vector((0, 1, 0))
        tan_h = camera.data.sensor_width / (2 * camera.data.lens)
        tan_v = tan_h * HEIGHT / WIDTH
        distance = 1e-3
        for k in range(8):
            corner = Vector(((hi if k & 1 else lo).x, (hi if k & 2 else lo).y, (hi if k & 4 else lo).z)) - centre
            depth = corner.dot(view)
            distance = max(distance, abs(corner.dot(right)) * margin / tan_h + depth,
                           abs(corner.dot(up)) * margin / tan_v + depth)
        radius = (hi - lo).length / 2
        camera.location = centre + view * distance
        camera.data.clip_start = max(radius * 0.01, 1e-4)
        camera.data.clip_end = radius * 50
        scene.render.filepath = os.path.join(out, "%s_%s.png" % (variant, name))
        bpy.ops.render.render(write_still=True)
        print("VISUAL_AUDIT", name, scene.render.filepath)
        for o in hidden:
            o.hide_render = False
        for slot, material in swapped:
            slot.material = material
    print("VISUAL_AUDIT_DONE", variant)


if __name__ == "__main__":
    main()
