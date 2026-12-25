"""Builds the P-51D visual meshes and exports them as one GLB.

  blender -b --factory-startup --python build.py -- --out p51d_visual.glb [--blend scene.blend] [--only prefix,...]

Every object is named after the node of p51d_model.gd that adopts it and is written in that node's own frame, so the app keeps
its hinges, gear rig and physics points. geometry.json supplies the shared dimensions.
"""
import argparse
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
sys.dont_write_bytecode = True

import bpy  # noqa: E402

from p51lib import *  # noqa: E402,F403
import p51lib  # noqa: E402

# Slot name -> sRGB, metallic, roughness, alpha. Previews only: the app binds its own materials by slot name.
p51lib.PALETTE.update({
    "skin_fuselage": ("c9ccd1", 0.9, 0.32, 1), "skin_wing": ("c9ccd1", 0.9, 0.32, 1), "skin_tail_v": ("c9ccd1", 0.9, 0.32, 1), "skin_tail_h": ("c9ccd1", 0.9, 0.32, 1), "skin_plain": ("c9ccd1", 0.9, 0.32, 1),
    "skin_ctrl": ("c9ccd1", 0.9, 0.32, 1), "skin_elev": ("c9ccd1", 0.9, 0.32, 1), "skin_rudder": ("bfc3c8", 0.3, 0.5, 1), "skin_nose": ("c9ccd1", 0.9, 0.32, 1), "skin_spinner": ("4a4d50", 0.2, 0.4, 1), "skin_glare": ("3f4a2a", 0.0, 0.7, 1),
    "red": ("b8232c", 0.0, 0.35, 1), "yellow": ("e9c227", 0.0, 0.4, 1),
    "tyre": ("1a1c20", 0.0, 0.75, 1), "rubber": ("16171a", 0.0, 0.7, 1), "gear_alloy": ("a7acb2", 0.7, 0.38, 1), "gear_dark": ("4a4d50", 0.5, 0.5, 1),
    "chrome": ("e6e8ea", 1.0, 0.08, 1), "steel": ("8b9299", 0.8, 0.35, 1), "dark": ("0c0d0f", 0.0, 0.85, 1), "burnt": ("5a4a40", 0.85, 0.45, 1),
    "prop": ("1b1c1f", 0.0, 0.5, 1), "prop_tip": ("e9c227", 0.0, 0.4, 1), "chromate": ("8a9a3c", 0.0, 0.6, 1), "interior": ("4f6440", 0.0, 0.7, 1),
    "glass": ("1c2733", 0.0, 0.04, 0.25), "lamp_glass": ("f2f0e6", 0.0, 0.05, 1), "black": ("121316", 0.0, 0.55, 1), "leather": ("4a3626", 0.0, 0.65, 1),
    "cloth": ("6b6142", 0.0, 0.85, 1), "flesh": ("d9a67a", 0.0, 0.6, 1), "strap": ("b9ad8a", 0.0, 0.85, 1), "dial": ("e8e8e0", 0.0, 0.5, 1), "white": ("e8e8e4", 0.0, 0.5, 1),
    "red_lens": ("d02020", 0.0, 0.1, 1), "green_lens": ("20b040", 0.0, 0.1, 1), "tail_lens": ("f4f4f0", 0.0, 0.1, 1),
})


def mechanical():
    import parts_mech as pm
    pm.emit("spinner", pm.spinner(), THRUST)
    b = pm.blade()
    for k in range(4):
        pm.emit(f"blade_{k}", b, PROP @ frame(basis=rot((0, 0, 1), k * math.pi / 2)))
    t, hub = pm.main_wheel()
    leg = pm.main_leg()
    for side in (1, -1):
        s = "right" if side > 0 else "left"
        flip = (lambda m: m) if side > 0 else (lambda m: m.mirrored())
        at = frame((side * pm.AXLE[0], pm.AXLE[1], pm.AXLE[2]))
        pm.emit(f"wheel_{s}_tire", flip(t), at)
        pm.emit(f"wheel_{s}_hub", flip(hub), at)
        pm.emit(f"main_strut_{s}", flip(leg))
    strut, t, hub = pm.tail_unit()
    steer = pm.steer_point()
    axle = frame((0, G["tail_axle"][1], G["tail_axle"][0]))
    pm.emit("tail_strut", strut, frame(steer))
    pm.emit("wheel_tail_tire", t, axle)
    pm.emit("wheel_tail_hub", hub, axle)


def fin_frame():
    return frame((0, 0, T["rudder_hinge_z"]))


def airframe():
    import parts_body as b
    import parts_ctrl as c
    b.fuselage()
    b.put("hood_slot", b.spine_lining(), closed=False)
    duct, lip = b.chin()
    b.put("carb_throat", duct, closed=False, flip=True)
    b.put("carb_intake", lip)
    b.put("exhaust_shroud", b.exhaust_slot(), closed=False)
    b.put("cowl_screws", b.band_screws(), closed=False)
    for side in (1, -1):
        for k in range(6):
            m, root = b.stack(k, side)
            b.put(f"exhaust_{'right' if side > 0 else 'left'}_{k}", m, frame(root * S), closed=False)
    b.scoop()
    throat, outlet = b.scoop_inside()
    b.put("scoop_throat", throat, closed=False)
    b.put("scoop_outlet", outlet, closed=False)
    b.put("scoop_exit_door", b.exit_door(), closed=False)
    orient(b.put("tail_well", b.tail_well_lining(), closed=False), lambda c: v3(0, -.35, 4.87) * S - c)
    b.carve(b.put("fin", b.fin(), fin_frame()), b.balance_cut(), "skin_tail_v")
    b.put("rudder", b.rudder(), fin_frame())
    b.put("rudder_tab", b.rudder_tab(), fin_frame())
    b.put("horn_rudder", b.rudder_fittings(), fin_frame(), closed=False)
    b.put("tail_seals", b.tail_seals(), closed=False)
    for side, name in ((1, "right"), (-1, "left")):  # drawn from the exit; the app turns and stretches it to the post
        b.put(f"rudder_cable_{name}", b.rudder_cable(side), frame(b.cable_exit(side) * S))
        c.point(f"cable_post_{name}", (b.cable_post(side) - v3(0, 0, b.sh.HZ)) * S, fin_frame())
    for name, mesh in (("root_fillet", b.wing_fillet()), ("stab_fillet", b.stab_fillet())):
        b.put(name + "_right", mesh, closed=False)
        b.put(name + "_left", mesh.mirrored(), closed=False)


def join(name, ob):
    """Merge an object into a node that exists already; both keep their own normals."""
    import bpy
    into = bpy.data.objects[name]
    with bpy.context.temp_override(active_object=into, object=into, selected_editable_objects=[into, ob], selected_objects=[into, ob]):
        bpy.ops.object.join()


def cabin():
    import parts_cabin as c
    glass, fr, base = c.windscreen()
    c.put("windscreen", glass, closed=False)
    c.put("windscreen_frame", fr, closed=False)
    join("anti_glare", c.put("windscreen_base", base, closed=False))  # one painted area, so a livery colours both
    glass, fr = c.hood()
    for name, mesh in (("canopy", glass), ("canopy_frame", fr)):
        c.shade(c.put(name, mesh, closed=False), c.nearest(*mesh.exact), tol=.0002)
    c.put("hood_rail_right", c.rail(1), closed=False)
    c.put("hood_rail_left", c.rail(-1), closed=False)
    c.put("cockpit_tub", c.cockpit(), closed=False)
    body, lens = c.gunsight()
    c.put("gunsight", body)
    c.put("gunsight_glass", lens, closed=False)
    c.put("armour_plate", c.armour())
    c.pilot()


def inner_wing():
    import parts_wing as w
    w.build()


def controls():
    import parts_ctrl as c
    c.build()


BUILDERS = {"mech": mechanical, "body": airframe, "cabin": cabin, "wing": inner_wing, "ctrl": controls}


def main():
    a = argparse.ArgumentParser()
    a.add_argument("--out")
    a.add_argument("--blend")
    a.add_argument("--only", default="")
    o = a.parse_args(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else [])
    bpy.ops.wm.read_homefile(use_empty=True)
    for key, fn in BUILDERS.items():
        if not o.only or key in o.only.split(","):
            fn()
    parts = [ob for ob in bpy.context.scene.objects if ob.type == "MESH"]  # the rest are the linkage's points
    face_outside(parts)
    total = 0
    for ob in sorted(parts, key=lambda x: x.name):
        ob.data.calc_loop_triangles()
        n = len(ob.data.loop_triangles)
        total += n
        print(f"P51 {ob.name}: {n} tris, slots {[m.name for m in ob.data.materials]}")
    print(f"P51 TOTAL {len(parts)} objects, {total} triangles")
    if o.blend:
        bpy.ops.wm.save_as_mainfile(filepath=str(Path(o.blend).resolve()))
    if o.out:
        bpy.ops.export_scene.gltf(filepath=str(Path(o.out).resolve()), export_format="GLB", export_yup=True, export_apply=True, export_texcoords=False, export_animations=False, export_skins=False, export_morph=False)
        print("P51 EXPORTED", o.out)


if __name__ == "__main__":
    main()
