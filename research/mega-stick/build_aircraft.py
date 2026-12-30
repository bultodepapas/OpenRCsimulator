#!/usr/bin/env python3
"""MGS-06: Mega Stick openrc-aircraft v2 data and wheel profiles. See docs/plans/mega-stick.md.

Inputs: the measured runtime geometry (assets/aircraft/mega-stick/geometry.json), the Ugly Stik
family donor for dimensionless aerodynamics (app/data/aircraft/stik_glow_61fx_2t.json), the HAN2365
and GP123 manual values in docs/research/mega-stick/2026-12-17-evidence.md, and owner decision
MGS-D3 (GP123, 26x12 three-blade, main gear 70 mm longer, tail ballast).

    python3 research/mega-stick/build_aircraft.py [--check] [--id <catalog id>]

MGS-16: the shape variants (AIRFRAMES) reuse the high wing's estimate and change only what their
geometry changes: wing span, area and height, sweep, the biplane's second wing, the moved gear,
the balance point, tail-volume terms and the wing-body dihedral effect. Approximations, stated in
each value's source.

Everything not taken from a manual or the model is an estimate and says so in its source.
"""
import argparse
import hashlib
import json
import math
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "research/aero"))
sys.path.insert(0, str(ROOT / "research/aircraft-standardization"))
sys.path.insert(0, str(ROOT / "research/p51/p51-06"))
from physical_identity import validate_physical_identity  # noqa: E402
from bem import bem_tables  # noqa: E402
from rate_moments import rate_moments_at_arp  # noqa: E402
from roll_damping import weissinger_derivatives  # noqa: E402
from aileron_effectiveness import derive_effectiveness  # noqa: E402
from wing_axes import aileron_moments, induced_yaw, level_angle, wing_rates  # noqa: E402

ID = "mega-stick"
DATA = ROOT / "app/data"
GEOMETRY = ROOT / "assets/aircraft/mega-stick/geometry.json"
DONOR = DATA / "aircraft/stik_glow_61fx_2t.json"
OUT = DATA / "aircraft/mega_stick.json"
WHEELS = DATA / "ground/mega_stick/wheel_profiles.json"
RHO = 1.225
SPEED = 20.0
EVIDENCE = "docs/research/mega-stick/2026-12-17-evidence.md"
MANUAL = "HAN2365 Ultra Stick 30cc ARF manual (" + EVIDENCE + ")"
GP = "GP123 V2 manual 2023-06-28 p.2 (" + EVIDENCE + ")"
EST = "research/mega-stick/build_aircraft.py, MGS-06 estimate"
GEO = "MGS-02: measured on the runtime model (assets/aircraft/mega-stick/geometry.json)"
AERO = "MGS-06: Ugly Stik family (stik_glow_61fx_2t) dimensionless aerodynamics at geometric similarity, unvalidated at this scale"
D3 = "owner decision MGS-D3 (2026-12-17)"
SPAN = 2.06  # reference span (the biplane's is Prandtl's equivalent-monoplane span)
SPAN_GEO = 2.06  # measured wing span
HIGH_SPAN = 2.06  # the high wing's measured span: the shared fuselage's scale against the Stik donor
BIPLANE_SIGMA = None
AREA = 0.878
TARGET_CG_X = 0.115
DIAMETER = 26 * 0.0254
PITCH = 12 * 0.0254
CAPACITY = 0.75
PROP = "MGS-06: research/p51/p51-06/bem.py, 26x12 three-blade estimated planform and effective pitch, no measured map"
SHAFT = "BG-03 GP123-class brake curve reused (research/big-gasser/build_aircraft.py), no dynamometer data"


# Measured 2026-12-17 per airframe (test_regime_consistency static Cm step at the 20 m/s trim); see aerodynamics().
CM0_REGIME_STEP = {"mega-stick": 0.0127, "mega-stick-low-wing": 0.014, "mega-stick-forward-sweep": 0.0123,
                   "mega-stick-aft-sweep": 0.0162, "mega-stick-glider": 0.0193, "mega-stick-biplane": 0.0258}
HIGH_GEOMETRY = ROOT / "assets/aircraft/mega-stick/geometry.json"
VARIANT = "MGS-16 variant estimate (research/mega-stick/build_aircraft.py)"
# Catalog ID: settings. The high wing keeps its original paths and values.
AIRFRAMES = {
    "mega-stick": dict(title="high wing"),
    "mega-stick-low-wing": dict(title="low wing", wing="low"),
    "mega-stick-forward-sweep": dict(title="5° forward-swept low wing", wing="low", sweep_deg=-5.0),
    "mega-stick-aft-sweep": dict(title="7.5° aft-swept low wing", wing="low", sweep_deg=7.5),
    "mega-stick-glider": dict(title="extended high wing", ailerons=(1.011, 1.426)),
    "mega-stick-biplane": dict(title="biplane", wing="low", biplane=True),
}
# The biplane's upper wing relative to its lower wing, from the master's "BIP · V143_ALA_BAJA" placement
# (-0.557, 0, +1.990) model units at 206 mm per unit: 115 mm forward, 410 mm up.
UPPER_WING = (-0.1147, 0.0, 0.4099)
# Aileron span stations (m from the centreline), measured in Blender 5.2.2 on the runtime GLBs (mesh_aileron_*): the
# glider keeps the high wing's ailerons 0.5 m further out; every other airframe has the high wing's.
AILERONS_HIGH = (0.511, 0.926)
BIPLANE_CD0_FACTOR = 1.30  # dimensional parasite drag of the cellule against the monoplane: second wing, struts, interference
PRANDTL = "Prandtl, Induced drag of multiplanes, NACA TN 182 (1924), eq. (5) and Table I"
SPEC = AIRFRAMES["mega-stick"]
AC_SHIFT = 0.0  # variant aerodynamic-centre shift (m aft) relative to the high wing
AREA_SINGLE = 0.878  # one wing's area at this airframe's span (the biplane's AREA is both wings)


def configure(airframe):
    """Point the module at one airframe: paths, span, area, balance point."""
    global ID, GEOMETRY, OUT, WHEELS, SPAN, SPAN_GEO, BIPLANE_SIGMA, AREA, AREA_SINGLE, TARGET_CG_X, SPEC, GEO, AC_SHIFT
    ID, SPEC = airframe, AIRFRAMES[airframe]
    stem = airframe.replace("-", "_")
    if airframe == "mega-stick":
        return
    GEOMETRY = ROOT / "assets/aircraft/mega-stick/variants" / airframe / "geometry.json"
    GEO = "MGS-16: measured on the runtime model (%s)" % GEOMETRY.relative_to(ROOT)
    OUT = DATA / "aircraft" / (stem + ".json")
    WHEELS = DATA / "ground" / stem / "wheel_profiles.json"
    if not GEOMETRY.is_file():
        return  # not derived yet
    high = json.loads(HIGH_GEOMETRY.read_text(encoding="utf-8"))["dimensions"]["span_m"]
    mine = json.loads(GEOMETRY.read_text(encoding="utf-8"))["dimensions"]["span_m"]
    SPAN = SPAN_GEO = round(2.06 * mine / high, 4)
    AREA_SINGLE = round(0.878 * mine / high, 4)
    AREA = round(AREA_SINGLE * (2 if SPEC.get("biplane") else 1), 4)
    # The balance point moves with the wing's aerodynamic centre: sweep at the mean-chord station (span / 4),
    # and for the biplane halfway to the staggered upper wing.
    AC_SHIFT = SPAN_GEO / 4 * math.tan(math.radians(SPEC.get("sweep_deg", 0.0)))
    if SPEC.get("biplane"):
        AC_SHIFT += UPPER_WING[0] / 2
        # Prandtl's equivalent monoplane: both laws (oracle and strips) see one wing of both wings' area at the span
        # b / sqrt((1 + sigma) / 2), so the strips' roll damping and induced flow match the oracle's.
        gap = UPPER_WING[2] / SPAN_GEO
        BIPLANE_SIGMA = (1 - 0.66 * gap) / (1.05 + 3.7 * gap)
        SPAN = round(SPAN_GEO / math.sqrt((1 + BIPLANE_SIGMA) / 2), 4)
    TARGET_CG_X = round(0.115 + AC_SHIFT, 4)


def wing_height_shift(m):
    """How far this airframe's wing sits above the high wing's (m, LE frame), measured on both models."""
    def mid(geometry):
        frame = Frame(geometry)
        b = geometry["mesh_bounds"]["mesh_wing_right"]
        return (frame.point(b["min"])[2] + frame.point(b["max"])[2]) / 2
    if ID == "mega-stick":
        return 0.0
    return mid(m["geometry"]) - mid(json.loads(HIGH_GEOMETRY.read_text(encoding="utf-8")))


def q(value, unit, kind="estimated", source=EST):
    return dict(value=value, unit=unit, kind=kind, source=source)


class Frame:
    """Model (+X right, +Y up, -Z nose) to the LE frame [x_aft, y_right, z_up] about the thrust line."""

    def __init__(self, geometry):
        self.y_thrust = geometry["thrust"]["rest_translation"][1]

    def point(self, p):
        return [p[2], p[0], p[1] - self.y_thrust]


def measured(geometry):
    frame = Frame(geometry)
    bounds = geometry["mesh_bounds"]
    hub = frame.point(geometry["thrust"]["rest_translation"])

    def union(*names):
        lo = [min(bounds[n]["min"][i] for n in names) for i in range(3)]
        hi = [max(bounds[n]["max"][i] for n in names) for i in range(3)]
        return lo, hi

    lo, hi = union("mesh_horizontal_tail", "mesh_elevator")
    h_chord = hi[2] - lo[2]
    h_span = hi[0] - lo[0]
    horizontal = dict(area=0.95 * h_span * h_chord, chord=h_chord, span=h_span,
                      position=frame.point([0.0, (lo[1] + hi[1]) / 2, lo[2] + 0.25 * h_chord]))
    lo, hi = union("mesh_vertical_tail", "mesh_rudder")
    v_chord = hi[2] - lo[2]
    v_height = hi[1] - lo[1]
    vertical = dict(area=0.75 * v_height * v_chord, chord=v_chord, height=v_height,
                    position=frame.point([0.0, lo[1] + 0.4 * v_height, lo[2] + 0.25 * v_chord]))
    wheels = {}
    for key, node in (("main_left", "wheel_left_axle"), ("main_right", "wheel_right_axle"), ("tail", "tailwheel_axle")):
        axle = geometry["articulations"][node]
        centre = frame.point(axle.get("model_translation", axle["rest_translation"]))
        radius = geometry["wheels"]["tailwheel" if key == "tail" else ("wheel_left" if key == "main_left" else "wheel_right")]["radius_m"]
        wheels[key] = dict(bottom=[centre[0], centre[1], centre[2] - radius], radius=radius)
    # The mesh centres differ from exact symmetry by tenths of a millimetre; contacts are symmetric.
    half = (abs(wheels["main_left"]["bottom"][1]) + abs(wheels["main_right"]["bottom"][1])) / 2
    wheels["main_left"]["bottom"][1], wheels["main_right"]["bottom"][1], wheels["tail"]["bottom"][1] = -half, half, 0.0
    lo, hi = union("mesh_core")
    return dict(frame=frame, hub=hub, horizontal=horizontal, vertical=vertical, wheels=wheels,
                fuselage=dict(front=frame.point([0, 0, lo[2]])[0]), geometry=geometry)


def inventory(m):
    """Mass build-up in kg and LE-frame mm. HAN2365 flying weight 5.4-6.35 kg includes the 33GX installation
    (1.384 kg), propeller, servos and radio; the remainder is the airframe structure split by component."""
    items = []

    def add(key, name, kg, x, y, z, size, source=EST, kind="estimated"):
        items.append(dict(id=key, name=name, mass=q(kg, "kg", kind, source),
                          position=q([x / 1000, y / 1000, z / 1000], "m", source=EST + ", component station on the model"),
                          size=q([v / 1000 for v in size], "m")))

    def pair(key, name, kg, x, y, z, size, source=EST):
        for side, sign in (("left", -1), ("right", 1)):
            add(key + "_" + side, side + " " + name, kg, x, sign * y, z, size, source)

    hub_x = m["hub"][0] * 1000
    frame = "airframe share of the " + MANUAL + " 5.4-6.35 kg flying weight less the listed 30 cc installation"
    add("engine", "GP123 V2 123 cc opposed twin", 2.300, hub_x + 90, 0, -20, [150, 300, 160], GP, "manual")
    add("ignition", "GP123 ignition", 0.202, -190, 0, 10, [90, 50, 30], GP, "manual")
    pair("muffler", "GP123 muffler", 0.165, hub_x + 120, 120, -80, [110, 60, 60], GP + ", 330 g pair")
    add("mount", "Standoffs and mount", 0.200, -230, 0, 0, [80, 120, 120])
    add("propeller", "26x12 three-blade and spinner", 0.430, hub_x, 0, 0, [70, 660, 660],
        EST + ", " + D3 + ", wood three-blade and carbon spinner")
    if ID == "mega-stick":
        pair("wing", "wing half with aileron, flap, joiner and servos", 0.760, 175, 450, 74, [420, 1030, 66], frame)
    else:
        ratio = SPAN_GEO / 2.06
        dz = wing_height_shift(m) * 1000
        sweep = math.tan(math.radians(SPEC.get("sweep_deg", 0.0)))
        source = frame + "; " + VARIANT + ", mass with span, station with the measured wing height and sweep"
        pair("wing", "wing half with aileron, flap, joiner and servos", round(0.760 * ratio, 4), 175 + 450 * ratio * sweep,
             450 * ratio, 74 + dz, [420, 1030 * ratio, 66], source)
        if SPEC.get("biplane"):
            ux, _, uz = (v * 1000 for v in UPPER_WING)
            pair("upper_wing", "upper wing half with aileron, flap and servos", 0.760, 175 + ux, 450, 74 + dz + uz,
                 [420, 1030, 66], source + ", upper wing placed as in the master")
            add("cabane", "Cabane and interplane struts", 0.180, 175 + ux / 2, 0, 74 + dz + uz / 2, [300, 900, 410],
                EST + ", " + VARIANT)
    add("fuselage", "Fuselage structure, hatch and tank tray", 1.250, 350, 0, 20, [1400, 150, 160], frame)
    add("horizontal_tail", "Stabilizer and elevator", 0.300, 1030, 0, 6, [240, 700, 13], frame)
    add("vertical_tail", "Fin and rudder", 0.130, 1080, 0, 140, [350, 12, 240], frame)
    gear = m["wheels"]
    if m["geometry"]["dimensions"].get("gear_shift_forward_m"):
        add("main_gear", "Wing-mounted trailing-link legs and wheels, 70 mm longer, moved forward", 0.560,
            gear["main_left"]["bottom"][0] * 1000, 0, gear["main_left"]["bottom"][2] * 1000 + 120, [90, 560, 240],
            EST + ", " + VARIANT + ", two oleo legs with wheels and doors")
    else:
        add("main_gear", "Main gear strap and wheels, 70 mm longer", 0.460, gear["main_left"]["bottom"][0] * 1000, 0, -180,
            [70, 470, 240], frame + ", plus 40 g for the longer strap (" + D3 + ")")
    add("tailwheel", "Tailwheel assembly", 0.060, gear["tail"]["bottom"][0] * 1000, 0, -110, [80, 30, 60], frame)
    pair("tail_servo", "elevator servo", 0.065, 900, 40, 30, [40, 20, 40], EST + ", 8-servo kit list in " + MANUAL)
    add("rudder_servo", "Rudder servo", 0.065, 900, 0, 30, [40, 20, 40], EST + ", 8-servo kit list in " + MANUAL)
    add("throttle_servo", "Throttle servo", 0.045, -140, 0, -20, [40, 20, 40])
    add("radio", "Receiver, 2S LiFe pack, switch and wiring", 0.230, 60, 0, -10, [200, 80, 60],
        EST + ", 6.6 V 2200 mAh receiver pack in " + MANUAL)
    add("ignition_pack", "Ignition battery and switch", 0.110, -90, 0, 0, [100, 40, 30])
    add("fuel_tank", "Tank 0.75 l, plumbing and straps", 0.120, -45, 0, 12, [181, 70, 78],
        EST + ", tank shell 181 x 70 x 78 mm outside on the model")
    mass = sum(i["mass"]["value"] for i in items)
    moment = sum(i["mass"]["value"] * i["position"]["value"][0] for i in items)
    ballast_x = gear["tail"]["bottom"][0] - 0.03
    ballast = (TARGET_CG_X * mass - moment) / (ballast_x - TARGET_CG_X)
    if ballast < 0:
        raise SystemExit(f"no tail ballast needed ({ballast:.3f} kg); revisit the inventory")
    add("tail_ballast", "Tail ballast", round(ballast, 4), ballast_x * 1000, 0, 50, [60, 30, 30],
        EST + f", solves the empty-tank balance point to the {MANUAL} 115 mm behind the leading edge ({D3})"
        + ("" if ID == "mega-stick" else f", moved {AC_SHIFT * 1000:+.0f} mm with the wing's aerodynamic centre ({VARIANT})"),
        "derived")
    density = (40 * 745 + 862) / 41000
    add("fuel_flight", "40:1 premix, full", round(CAPACITY * density, 6), -45, 0, 12, [171, 64, 70])
    items[-1]["energy_source"] = "gasoline"
    items[-1]["mass"].update(kind="derived", source="MGS-06: 0.75 l x gasoline_premix_40_1 in app/data/fuels/openrc-fuel-registry.json")
    return items, ballast


def scale_point(p, factor):
    return [v * factor for v in p]


def aerodynamics(donor, m, mass, cg):
    ref = json.loads(json.dumps(donor["reference"]))
    aero = json.loads(json.dumps(donor["aero"]))
    # The fuselage is the high wing's on every airframe: body terms scale with the high wing's span, not the variant's.
    similar = HIGH_SPAN / donor["reference"]["wing_span"]["value"]
    chord = AREA / SPAN
    if ID == "mega-stick":
        ref["wing_area"] = q(AREA, "m2", "manual", MANUAL + " p.2, 1360 sq in")
        ref["wing_span"] = q(SPAN, "m", "manual", MANUAL + " p.2, 81.0 in")
    else:
        ref["wing_area"] = q(AREA, "m2", "derived", MANUAL + " p.2 1360 sq in scaled with the measured span ("
                             + GEO + ")" + ("; biplane: both wings (total area); kind estimated" if SPEC.get("biplane") else ""))
        if SPEC.get("biplane"):
            ref["wing_area"]["kind"] = "estimated"
        ref["wing_span"] = q(SPAN, "m", "derived", MANUAL + " p.2 81.0 in scaled with the measured span (" + GEO + ")")
        if SPEC.get("biplane"):
            ref["wing_span"] = q(SPAN, "m", "estimated", f"{VARIANT}: Prandtl's equivalent-monoplane span of the two "
                                 f"{SPAN_GEO} m wings, b / sqrt((1 + sigma) / 2), sigma {BIPLANE_SIGMA:.3f} at G/b "
                                 f"{UPPER_WING[2] / SPAN_GEO:.3f} ({PRANDTL}); an aerodynamic reference, not the drawn span")
    ref["mean_chord"] = q(chord, "m", "derived", "wing area / span (rectangular planform)")
    arp = donor["reference"]["aero_reference_point"]["value"]
    # The chordwise fraction applies to one wing's physical chord (the biplane's reference chord S/b spans both wings).
    ref["aero_reference_point"] = q([arp[0] / donor["reference"]["mean_chord"]["value"] * AREA_SINGLE / SPAN_GEO + AC_SHIFT, 0.0,
                                     -m["frame"].y_thrust + (UPPER_WING[2] / 2 if SPEC.get("biplane") else 0.0)], "m", "derived",
                                    AERO + "; chordwise fraction kept, height = wing chord line above the thrust line (" + GEO + ")"
                                    + ("" if ID == "mega-stick" else "; " + VARIANT + ", moved with the wing's aerodynamic centre"))
    aero["source"] = AERO
    surfaces = aero["surfaces"]
    for group in (aero["coefficients"], aero["reference_coefficients"], aero["envelope"], surfaces,
                  surfaces["horizontal"], surfaces["vertical"], aero.get("ground_effect", {})):
        for value in group.values():
            if isinstance(value, dict) and "value" in value:
                value.update(kind="borrowed", source=AERO)
    surfaces["body_crossflow_area"] = q(donor["aero"]["surfaces"]["body_crossflow_area"]["value"] * similar ** 2, "m2", "derived", AERO)
    surfaces["body_crossflow_position"] = q(scale_point(donor["aero"]["surfaces"]["body_crossflow_position"]["value"], similar),
                                            "m", "derived", AERO)
    h, v = surfaces["horizontal"], surfaces["vertical"]
    h["area"] = q(m["horizontal"]["area"], "m2", "derived", GEO + ", 0.95 x span x chord of stabilizer and elevator")
    h["position"] = q(m["horizontal"]["position"], "m", "derived", GEO + ", quarter chord")
    v["area"] = q(m["vertical"]["area"], "m2", "derived", GEO + ", 0.75 x height x chord of the swept fin and rudder "
                  "(triangular fin plus rectangular rudder)")
    v["position"] = q(m["vertical"]["position"], "m", "derived", GEO + ", quarter chord at 40 % height")
    # Re-evaluate loading and arm dependent terms about the wet CG (Big Gasser BG-05 method).
    cl = mass * 9.80665 / (0.5 * RHO * SPEED ** 2 * AREA)
    ah = h["lift_slope"]["value"] / (1 - h["downwash_gradient"]["value"]) * h["area"]["value"] / AREA
    arm = (h["position"]["value"][0] - cg[0]) / chord
    cy = -v["lift_slope"]["value"] * v["area"]["value"] / AREA
    vx, _, vz = v["position"]["value"]
    yaw = (vx - cg[0]) / SPAN
    coeff = aero["coefficients"]
    clq, cyr = 2 * ah * arm, -2 * cy * yaw
    cmq, cnr = rate_moments_at_arp(cmq_cg=-2 * ah * arm ** 2, cnr_cg=2 * cy * yaw ** 2 - 0.03, clq=clq, cyr=cyr,
                                   cg_aft_of_arp=cg[0] - ref["aero_reference_point"]["value"][0], chord=chord, span=SPAN)
    changes = dict(CLq=clq, Cmq=cmq, CYp=2 * cy * (vz - cg[2]) / SPAN, CYr=cyr, Cnr=cnr)
    for key, value in changes.items():
        coeff[key] = q(value, coeff[key]["unit"], "derived", AERO + f", wet CG and {SPEED:g} m/s reference")
        if key in ("Cmq", "Cnr"):
            coeff[key]["source"] += "; CG damping transferred to ARP by research/aero/rate_moments.py"
    rate_cross_terms(coeff, cl, cy, v, cg, ref["aero_reference_point"]["value"])
    # Static lateral-directional totals from the flight-identified sister airframe (Ultra Stick 25e, Dorobantu 2013
    # eq. 3.26). The fin terms follow the loader's consistency law; the body terms take the remainder.
    arp = ref["aero_reference_point"]["value"]
    fin_arm = v["position"]["value"][0] - arp[0]
    fin_height = v["position"]["value"][2] - arp[2]
    fin = v["lift_slope"]["value"] * v["area"]["value"] / AREA
    identified = dict(Cnb=0.046, CYb=-0.35, Clb=-0.039)
    if ID != "mega-stick":
        identified["Clb"] = round(identified["Clb"] + dihedral_change(cl), 5)
    sister = ("Ultra Stick 25e flight-identified total (Dorobantu 2013 eq. 3.26, "
              "docs/research/flight-dynamics/stik-lateral-directional-2026-10-18/README.md); same design family")
    surfaces["body_cn_beta"] = q(identified["Cnb"] - fin * fin_arm / SPAN, "1/rad", "derived", sister + ", less the fin term")
    surfaces["body_cy_beta"] = q(identified["CYb"] + fin, "1/rad", "derived", sister + ", less the fin term")
    if ID != "mega-stick":
        # A variant keeps the high wing's fuselage: its body terms keep their dimensional value, referred to this
        # wing's area and span, and the totals are body plus this airframe's fin (a copied total would scale the
        # fuselage with the wing: a positive, refused body Cn_beta on the glider and the biplane).
        high = json.loads((DATA / "aircraft/mega_stick.json").read_text(encoding="utf-8"))
        hs, hr = high["aero"]["surfaces"], high["reference"]
        s_high, b_high = hr["wing_area"]["value"], hr["wing_span"]["value"]
        body = VARIANT + ", the high wing's body term (mega_stick.json) at the same dimensional value, referred to this wing"
        surfaces["body_cn_beta"] = q(round(hs["body_cn_beta"]["value"] * s_high * b_high / (AREA * SPAN), 5), "1/rad", "derived", body)
        surfaces["body_cy_beta"] = q(round(hs["body_cy_beta"]["value"] * s_high / AREA, 5), "1/rad", "derived", body)
        identified["Cnb"] = surfaces["body_cn_beta"]["value"] + fin * fin_arm / SPAN
        identified["CYb"] = surfaces["body_cy_beta"]["value"] - fin
        sister = VARIANT + ", body term plus this airframe's fin term (loader consistency law); " + sister
    surfaces["wing_body_cl_beta"] = q(identified["Clb"] + fin * fin_height / SPAN, "1/rad", "derived", sister + ", less the fin term")
    cy_r = fin * v["control_effectiveness"]["value"]
    consistent = dict(CYdr=cy_r, Cndr=-cy_r * fin_arm / SPAN, Cldr=cy_r * fin_height / SPAN,
                      Cnb=identified["Cnb"], Clb=identified["Clb"], CYb=identified["CYb"])
    for key, value in consistent.items():
        kind = "borrowed" if key in identified else "derived"
        coeff[key] = q(value, coeff[key]["unit"], kind, sister if key in identified else
                       AERO + ", fin force and arm (loader consistency law)")
    # The borrowed Stik Cm0 leaves the global-derivative law 0.0128 nose-down of the local strip law on this geometry
    # (test_regime_consistency at the 20 m/s trim: local +0.0059, oracle -0.0069). Cm0 belongs to the global law, so
    # it takes that measured step and the regime switch carries no trim jump; the derivatives already agree.
    if ID != "mega-stick":
        planform_terms(coeff)
        tail_volume_terms(coeff, h, cg, chord)
    aileron_gain(coeff, surfaces)  # every airframe: the Stik's gain belongs to the Stik's wing (test_aileron_regimes)
    wing_in_body_axes(coeff, cl, cy, v, cg, arp)
    cm0 = coeff["Cm0"]["value"] + CM0_REGIME_STEP.get(ID, 0.0)
    coeff["Cm0"] = q(round(cm0, 5), "1", "derived", AERO + "; Stik Cm0 shifted by the measured local-versus-oracle static "
                     "step at the 20 m/s trim (app/tests/test_regime_consistency.gd)")
    return ref, aero


def rate_cross_terms(coeff, cl, cy_fin, v, cg, arp):
    """MGS-16: the Mega Stick's wing loading differs from the Stik's, so its Clr, Cnp and Cnr follow the FWU-39 fleet rule
    (research/glow-engines/stik_witness.py fleet_rule) on its own CL_ref and fin, about the CG and transferred to the
    ARP with the runtime's signs: Clr = CL/4 + fin, Cnp = -CL/8 + fin, Cnr = -0.25 CD0 + fin + body -0.0013."""
    vx, _, vz = v["position"]["value"]
    l_v, z_v = vx - cg[0], vz - cg[2]
    dx, dz = cg[0] - arp[0], cg[2] - arp[2]
    fin_cross = -2 * l_v * z_v / SPAN ** 2 * cy_fin
    cyp, cyr = coeff["CYp"]["value"], coeff["CYr"]["value"]
    rule = "FWU-39 fleet rule (research/glow-engines/stik_witness.py fleet_rule) on this airframe's CL_ref %.4f at %g m/s " \
           "and fin, about the CG, transferred to the ARP (%s); derived, not measured" % (cl, SPEED, EST if ID == "mega-stick" else VARIANT)
    values = dict(Clr=cl / 4 + fin_cross + dz * cyr / SPAN, Cnp=-cl / 8 + fin_cross - dx * cyp / SPAN,
                  Cnr=-0.25 * coeff["CD0"]["value"] + 2 * (l_v / SPAN) ** 2 * cy_fin - 0.0013 - dx * cyr / SPAN)
    for key, value in values.items():
        coeff[key] = q(value, coeff[key]["unit"], "derived", rule)


def wing_in_body_axes(coeff, cl, cy_fin, v, cg, arp):
    """FWU-48: turn the wing's stability-axis roll and yaw terms into the body axes of the coefficient table, and take the
    yaw of uneven lift and of the ailerons from this wing's own lattice (research/aero/wing_axes.py). Runs last, on the final
    Clp, Clda, CLa and CL0. The fin and body shares stay as they are."""
    value = {key: coeff[key]["value"] for key in coeff}
    y1, y2 = SPEC.get("ailerons", AILERONS_HIGH)
    chord = AREA / SPAN
    factors = induced_yaw(SPAN, [(0.0, chord), (SPAN / 2, chord)], lambda y: float(y1 <= y <= y2), kappa=0.9,
                          quarter_chord_sweep_deg=SPEC.get("sweep_deg", 0.0))
    angle = level_angle(cl, value["CL0"], value["CLa"])
    z_v = v["position"]["value"][2]
    fin_roll = 2 * cy_fin * ((z_v - cg[2]) / SPAN) ** 2 + (cg[2] - arp[2]) * value["CYp"] / SPAN
    before = (value["Clp"] - fin_roll, cl / 4, -cl / 8, -0.25 * value["CD0"])
    after = wing_rates(angle, cl, factors, clp=before[0], cnr=before[3])
    why = "; FWU-48: wing share in body axes (research/aero/wing_axes.py)"
    for key, old, new in zip(("Clp", "Clr", "Cnp", "Cnr"), before, after):
        coeff[key] = q(value[key] + new - old, coeff[key]["unit"], coeff[key]["kind"], coeff[key]["source"] + why)
    roll, yaw = aileron_moments(angle, cl, factors, clda=value["Clda_right"])
    for side, sign in (("right", 1), ("left", -1)):
        coeff["Clda_" + side] = q(sign * roll, "1/rad", coeff["Clda_" + side]["kind"], coeff["Clda_" + side]["source"] + why)
        coeff["Cnda_" + side] = q(sign * yaw, "1/rad", "derived", AERO + why + ", induced drag K CL Clda with K from the lattice")


def planform_terms(coeff):
    """MGS-16: the borrowed Stik CLa, Clp and k_induced belong to the high wing's planform (geometric similarity).
    A variant whose wing differs (aspect ratio by more than 1 %, sweep, or the biplane) multiplies them by the
    kappa-Weissinger lattice ratio of its own wing to the high wing (research/aero/roll_damping.py, kappa 0.9, the fleet
    generators' section factor; the borrowed CLa includes the tail, so kappa cannot be fitted to it), and k_induced by
    the ratio of the aspect ratios.

    Biplane: Prandtl's equivalent monoplane. Both wings are the reference area; the mutual-interference factor
    sigma(G/b) gives the cellule's induced drag (1 + sigma)/2 * L^2 / (pi q b^2), i.e. an effective span
    b / sqrt((1 + sigma)/2). Parasite drag is referred to the doubled area at the monoplane's dimensional value times
    BIPLANE_CD0_FACTOR; the body terms follow the general variant rule in aerodynamics(). Not modelled: stagger and
    decalage (zero-lift angle, lift split between the wings) and the ground-effect fit (borrowed as for one wing). A
    two-surface treatment is the unification plan's station-record step (FWU-40)."""
    sweep = SPEC.get("sweep_deg", 0.0)
    span, why = SPAN, VARIANT + ", planform scaling"
    if SPEC.get("biplane"):
        why = (f"{VARIANT}, biplane equivalent monoplane: G/b {UPPER_WING[2] / SPAN_GEO:.3f} (410 mm gap), sigma "
               f"{BIPLANE_SIGMA:.3f} ({PRANDTL}), reference span {SPAN} m on both wings' area")
    aspect_high, aspect = 2.06 ** 2 / 0.878, span ** 2 / AREA
    if not SPEC.get("biplane") and not sweep and abs(aspect / aspect_high - 1) <= 0.01:
        return False
    kappa = 0.9
    cla_high, clp_high = weissinger_derivatives(2.06, 0.878, 1.0, kappa=kappa)
    cla_mine, clp_mine = weissinger_derivatives(span, AREA, 1.0, sweep, kappa=kappa)
    lattice = (f"; aspect ratio {aspect:.2f} against the high wing's {aspect_high:.2f}"
               + (f", quarter-chord sweep {sweep:g} deg" if sweep else "")
               + f"; kappa-Weissinger lattice ratio (research/aero/roll_damping.py, kappa {kappa})")
    estimated = dict(
        CLa=(coeff["CLa"]["value"] * cla_mine / cla_high, "; Stik CLa scaled" + lattice
             + ("; open: stagger and decalage (zero-lift angle, lift split between the wings) and the ground-effect fit "
                "are not modelled; two-surface treatment is FWU-40" if SPEC.get("biplane") else "")),
        Clp=(coeff["Clp"]["value"] * clp_mine / clp_high, "; Stik Clp scaled" + lattice),
        k_induced=(coeff["k_induced"]["value"] * aspect_high / aspect, "; Stik k_induced times the aspect-ratio ratio" + lattice))
    if SPEC.get("biplane"):
        estimated["CD0"] = (coeff["CD0"]["value"] * BIPLANE_CD0_FACTOR * AREA_SINGLE / AREA,
                            f"; monoplane parasite drag x{BIPLANE_CD0_FACTOR} (second wing, struts, interference) "
                            "referred to both wings' area")
    for key, (value, detail) in estimated.items():
        coeff[key] = q(round(value, 5), coeff[key]["unit"], "estimated", why + detail)
    # Aileron authority: the same aileron chord, so the strip-theory rolling moment goes with y2^2 - y1^2 of its span
    # stations (both wings on the biplane), referred to this wing's S b; the local law's gain is then authored to it.
    y1, y2 = SPEC.get("ailerons", AILERONS_HIGH)
    pairs = 2 if SPEC.get("biplane") else 1
    ratio = pairs * (y2 ** 2 - y1 ** 2) / (AILERONS_HIGH[1] ** 2 - AILERONS_HIGH[0] ** 2) * 2.06 * 0.878 / (SPAN * AREA)
    if abs(ratio - 1) > 0.01:
        detail = (f"; Stik aileron derivative times the strip-theory moment ratio {ratio:.3f}: aileron stations "
                  f"{y1}-{y2} m against the high wing's {AILERONS_HIGH[0]}-{AILERONS_HIGH[1]} m"
                  + (" on both wings" if pairs == 2 else "") + ", referred to this wing's S b (measured on the runtime GLB)")
        for key in ("Clda_right", "Clda_left"):
            coeff[key] = q(round(coeff[key]["value"] * ratio, 5), coeff[key]["unit"], "estimated", why + detail)
    return True


def aileron_gain(coeff, surfaces):
    """The local law's aileron gain authored so its six-strip roll derivative equals the oracle's Clda
    (research/aero/aileron_effectiveness.py, FWU-38 step 2 antisymmetric map), as the Extra and Timber generators do."""
    h = surfaces["horizontal"]
    share = h["lift_slope"]["value"] * h["area"]["value"] / AREA  # the D11-R1 inputs (stik_witness.aileron)
    tau = derive_effectiveness(AREA, SPAN, coeff["CLa"]["value"], share, coeff["Clda_right"]["value"])
    surfaces["wing_aileron_effectiveness"] = q(round(tau, 6), "1", "derived", VARIANT + "; six-strip induced-map "
                                               "calibration (research/aero/aileron_effectiveness.py, FWU-38 step 2 "
                                               "antisymmetric map) to this airframe's Clda")
    if ID == "mega-stick":
        surfaces["wing_aileron_effectiveness"]["source"] = surfaces["wing_aileron_effectiveness"]["source"].replace(VARIANT, EST)


def dihedral_change(cl):
    """Change of the wing-body dihedral effect from the high wing (DATCOM-style estimates, per rad).
    Wing height: 1.2 sqrt(A) (z_w / b) (2 d / b) about 0.014 each side of the fuselage, so a low wing loses
    0.028. Sweep: -CL tan(sweep) / (2 (1 + 4 / A)). A biplane averages its high and low wings."""
    aspect = 2.06 ** 2 / 0.878
    low = 0.028 if SPEC.get("wing") == "low" else 0.0
    if SPEC.get("biplane"):
        low /= 2
    sweep = -cl * math.tan(math.radians(SPEC.get("sweep_deg", 0.0))) / (2 * (1 + 4 / aspect))
    return low + sweep


def tail_volume_terms(coeff, h, cg, chord):
    """Pitch stability and elevator power follow the tail volume: a larger or staggered wing sees the same tail
    as a smaller lever. Scale the tail part of Cma and all of Cmde by the volume ratio to the high wing."""
    high = json.loads((DATA / "aircraft/mega_stick.json").read_text(encoding="utf-8"))
    h_high = high["aero"]["surfaces"]["horizontal"]
    ref_high = high["reference"]
    cg_high = high["balance"]["plan_cg"]["value"]

    def volume(area, arm_from, h_area, h_x, c):
        return h_area * (h_x - arm_from) / (area * c)
    v_high = volume(ref_high["wing_area"]["value"], ref_high["aero_reference_point"]["value"][0], h_high["area"]["value"],
                    h_high["position"]["value"][0], ref_high["mean_chord"]["value"])
    v_mine = volume(AREA, cg[0] - (cg_high[0] - ref_high["aero_reference_point"]["value"][0]) * chord
                    / ref_high["mean_chord"]["value"], h["area"]["value"], h["position"]["value"][0], chord)
    ratio = v_mine / v_high
    cla = coeff["CLa"]["value"]
    wing_term = cla * (cg_high[0] - ref_high["aero_reference_point"]["value"][0]) / ref_high["mean_chord"]["value"]
    tail_term = wing_term - high["aero"]["coefficients"]["Cma"]["value"]
    source = AERO + "; " + VARIANT + f", tail volume {ratio:.3f} of the high wing's"
    coeff["Cma"] = q(round(wing_term - tail_term * ratio, 5), "1/rad", "derived", source)
    coeff["Cmde"] = q(round(high["aero"]["coefficients"]["Cmde"]["value"] * ratio, 5), "1/rad", "derived", source)


def wake(m, surfaces):
    def piece(key, span, direction, root_z):
        x = surfaces[key]["position"]["value"][0]
        area = surfaces[key]["area"]["value"] / (2 if key == "horizontal" else 1)
        return dict(surface=key, area=q(area, "m2", "derived", GEO),
                    root=q([x, 0.0, root_z], "m"), span_dir=q(direction, "1"), span=q(span, "m"),
                    chords=q([1.1 * area / span, 0.9 * area / span], "m", "derived", GEO + ", near-rectangular"))

    h, v = m["horizontal"], m["vertical"]
    pieces = [piece("vertical", v["height"], [0.0, 0.0, 1.0], h["position"][2])]
    pieces += [piece("horizontal", h["span"] / 2, [0.0, sign, 0.0], h["position"][2]) for sign in (-1.0, 1.0)]
    source = "borrowed P51-12/26 tail wash estimates (as Big Gasser BG-05), unmeasured"
    return dict(hub=q(m["hub"], "m", "derived", GEO), pieces=pieces,
                wash_factor=q([0.8, 1.8], "1", "borrowed", source), swirl_factor=q(0.6, "1", "borrowed", source),
                vertical_drift=q(0.56, "1", "borrowed", source), propeller_sidewash=q(1.0, "1", "borrowed", source))


def disc_loads(planform, ct, blades):
    pi = math.pi
    solidity = blades / 2 * sum((b[0] - a[0]) * (a[1] + b[1]) for a, b in zip(planform, planform[1:])) / pi
    normal, moment = [[0.0, 0.0]], [[0.0, 0.0]]
    for j, thrust in ct[1:]:
        log = math.log1p((pi / j) ** 2)
        lift = 3 * j / (2 * pi) * (16 * thrust / (solidity * pi * pi * j) + 0.02)
        n = solidity * pi * j * j / 16 * (lift + 0.9 * j * log + pi / j * 0.02)
        mo = solidity * pi * j * j / 32 * (2 * pi / (3 * j) * lift + 0.9 * pi * (1 - (j / pi) ** 2 * log) - pi / j * 0.02)
        normal.append([j, round(max(0.0, n), 6)])
        moment.append([j, round(max(0.0, mo), 6)])
    return normal, moment


def propulsion(m, cg, surfaces):
    blade = [[0.2, 0.10], [0.4, 0.14], [0.6, 0.13], [0.8, 0.10], [1.0, 0.04]]
    ct, cp = bem_tables(DIAMETER, PITCH, 3, blade, pitch_factor=1.10)
    normal, moment = disc_loads(blade, ct, 3)
    curve = [[1000., 700.], [1500., 1100.], [2000., 1550.], [3000., 2440.],
             [4000., 3500.], [5000., 4620.], [6000., 5760.], [6700., 6470.],
             [7000., 6350.], [7600., 6010.], [8200., 5180.], [8900., 2950.], [9600., 820.]]

    def friction(rpm):
        return (0.5 + 0.14 * rpm / 1000) * math.tau * rpm / 60

    def static_load(rpm):
        return cp[0][1] * RHO * (rpm / 60) ** 3 * DIAMETER ** 5

    low, high = curve[0][0], curve[-1][0]
    for _ in range(50):
        r = (low + high) / 2
        brake = next(p + (r - a) * (t - p) / (b - a) for (a, p), (b, t) in zip(curve, curve[1:]) if a <= r <= b)
        if brake > static_load(r):
            low = r
        else:
            high = r
    # Carburettor idle stop: below the manual's 1500 rpm range floor. At 1500 rpm the 26x12 three-blade makes about
    # 14 N statically, more than the wheels' rolling breakaway hold (about 11 N), so the airplane would creep and no
    # parked runway pose exists; at 1250 rpm it makes about 10 N.
    idle = 1250.0
    peak_rpm, peak_w = max(curve, key=lambda pair: pair[1])
    shaft = dict(power_curve=q(curve, "rpm, W", source=SHAFT),
                 friction_torque=q([0.5, 0.14], "N·m, N·m/krpm", "borrowed", "P51-05 gasoline twin surrogate"),
                 idle_power=q(friction(idle) + static_load(idle), "W", "derived", SHAFT + ", static idle equilibrium"),
                 peak_indicated_power=q(max(w + friction(rpm) for rpm, w in curve), "W", "derived", SHAFT + ", brake plus friction"))
    engine = dict(name="GP123 V2 123 cc twin", shaft=shaft,
                  peak_power=q(peak_w, "W", source=SHAFT), peak_power_rpm=q(peak_rpm, "rpm", source=SHAFT),
                  max_rpm_static=q(round(low, 5), "rpm", "derived", PROP + ", WOT torque balance at 1.225 kg/m3"),
                  idle_rpm=q(idle, "rpm", "estimated", GP + " 1500-8900 rpm range; idle stop set lower so the 26x12 "
                                                                  "three-blade's idle thrust stays below the rolling breakaway hold"),
                  lag_time_constant=q(0.4, "s", source=EST + ", fallback only"))
    mc = PROP + ", P51-05 McCormick estimate"
    prop = dict(name="26x12 three-blade (estimated)", diameter=q(DIAMETER, "m", "manual", GP + " p.5 three-blade size, " + D3),
                rotation="clockwise_from_rear", ct_table=q(ct, "1", "derived", PROP), cp_table=q(cp, "1", "derived", PROP),
                rotating_inertia=q(0.33 * DIAMETER ** 2 / 12 + 0.002, "kg·m2", "derived", EST + ", 330 g blade set plus spinner and crank"),
                thrust_angles=q([0.0, 0.0], "deg", source=GEO + ", crankshaft axis on the model"),
                thrust_line_offset=q([a - b for a, b in zip(m["hub"], cg)], "m", "derived", GEO + ", wet CG"),
                normal_force=q(normal, "1", "derived", mc), pfactor_moment=q(moment, "1", "derived", mc),
                slipstream=wake(m, surfaces))
    fuel = dict(law="gasoline_bsfc_v1", tank_id="main_tank", bsfc=q(0.50, "kg/kWh", "borrowed", "P51 FUEL-05c"),
                idle_flow=q(0.00008, "kg/s", "borrowed", "P51 FUEL-05c"))
    return dict(id="propulsion_main", kind="glow_prop", engine=engine, propeller=prop, fuel_consumption=fuel,
                description="GP123 gasoline twin on a 26x12 three-blade: shaft balance, normal force, P-factor and tail wash.")


def ground(m, mass, cg):
    main = m["wheels"]["main_right"]["bottom"]
    tail = m["wheels"]["tail"]["bottom"]
    pitch = math.atan2(tail[2] - main[2], tail[0] - main[0])

    def arm(p):
        return math.cos(pitch) * (cg[0] - p[0]) + math.sin(pitch) * (cg[2] - p[2])

    share = arm(main) / (arm(main) - arm(tail))
    total = mass * (0.36 * 240) ** 2
    contacts, wheels = [], {}
    for name in ("main_left", "main_right", "tail"):
        aft = name == "tail"
        point = m["wheels"][name]["bottom"]
        radius = m["wheels"][name]["radius"]
        k = total * (share if aft else (1 - share) / 2)
        inertia = 0.5 * (0.020 if aft else 0.060) * radius ** 2
        contacts.append(dict(id="contact_" + name, name=name, position=q(point, "m", "derived", GEO + ", tire bottom"),
                             stiffness=q(k, "N/m", source=EST + ", fleet frequency rule with static load split"),
                             damping=q(0.6 * math.sqrt(k * mass / 3), "N·s/m", source=EST + ", 0.3 damping ratio, mass/3 per support"),
                             max_compression=q(0.020 if aft else 0.035, "m"),
                             max_steering=q(-30.0 if aft else 0.0, "deg")))
        wheels[name] = dict(wheel_radius=q(radius, "m", "derived", GEO),
                            wheel_inertia=q(inertia, "kg·m2", source=EST + ", disk, main 60 g or tail 20 g"),
                            spin_relaxation=q(0.03, "s", "borrowed", "GP-02 shared tire relaxation"),
                            brake_torque=q(0.0, "N·m"), brake_availability="unspecified")
    gear = dict(description=("Wing-mounted trailing-link legs moved forward and 70 mm longer (MGS-16, MGS-D3)"
                             if m["geometry"]["dimensions"].get("gear_shift_forward_m") else
                             "Fixed strap gear 70 mm longer than drawn (MGS-D3)") + ", rudder-linked tailwheel, estimated compliance",
                contacts=contacts, rolling_resistance=q(0.04, "1"), side_friction=q(0.8, "1"),
                peak_slip_angle=q(6.0, "deg"), breakaway_factor=q(1.25, "1"))
    profile = dict(description="Mega Stick estimated wheel inertia and friction", contacts=wheels)
    return gear, dict(format="openrc-wheel-profiles v1", description="Mega Stick wheels", profiles={ID: profile})


def crash_hull(donor, m):
    # Fuselage and tail probes at the high wing's similarity; the wing probes are then moved to this airframe's wing.
    similar = HIGH_SPAN / donor["reference"]["wing_span"]["value"]
    probes = [scale_point(p, similar) for p in donor["crash_hull"]["value"]]
    ids = list(donor["crash_hull_ids"])
    components = list(donor["crash_hull_components"])
    hub = m["hub"]
    if "probe_spinner_tip" in ids:
        probes[ids.index("probe_spinner_tip")] = [hub[0] - 0.08, 0.0, 0.0]
    for sign, side in ((-1, "left"), (1, "right"), (0, "bottom")):
        r = DIAMETER / 2
        probes.append([hub[0], sign * r / math.sqrt(2), -r / math.sqrt(2) if sign else -r])
        ids.append("probe_propeller_" + side)
        components.append("propeller")
    if ID != "mega-stick":
        ratio = SPAN_GEO / 2.06
        dz = wing_height_shift(m)
        sweep = math.tan(math.radians(SPEC.get("sweep_deg", 0.0)))
        wing = [i for i, name in enumerate(ids) if name.startswith("probe_wing_")]
        for i in wing:
            x, y, z = probes[i]
            probes[i] = [x + abs(y * ratio) * sweep, y * ratio, z + dz]
        if SPEC.get("biplane"):
            for i in wing:
                x, y, z = probes[i]
                probes.append([x + UPPER_WING[0], y, z + UPPER_WING[2]])
                ids.append(ids[i].replace("probe_wing_", "probe_upper_wing_"))
                components.append(components[i])
    tail = m["wheels"]["tail"]["bottom"]
    if "probe_tail_skid" in ids:
        # Aft of and above the tail-wheel contact: a hull probe may not coincide with a wheel support.
        probes[ids.index("probe_tail_skid")] = [tail[0] + 0.04, 0.0, tail[2] + 0.04]
    return probes, ids, components


def build():
    geometry = json.loads(GEOMETRY.read_text(encoding="utf-8"))
    donor = json.loads(DONOR.read_text(encoding="utf-8"))
    m = measured(geometry)
    items, ballast = inventory(m)
    mass = sum(i["mass"]["value"] for i in items)
    cg = [sum(i["mass"]["value"] * i["position"]["value"][k] for i in items) / mass for k in range(3)]
    ref, aero = aerodynamics(donor, m, mass, cg)
    gear, wheels = ground(m, mass, cg)
    axes = ("aileron", "elevator", "rudder")
    art = geometry["articulations"]
    throws = (round(sum(abs(v) for v in art["aileron_left_hinge"]["range_deg"]) / 2, 1),
              round(max(abs(v) for v in art["elevator_hinge"]["range_deg"]), 1),
              round(max(abs(v) for v in art["rudder_hinge"]["range_deg"]), 1))
    low_rate = (0.447, 0.49, 0.50)  # HAN2365 p.27 low/high throw ratios: aileron (30+25)/(68+55), elevator 27/55, rudder 35/70
    rates = {k: q(r, "1", "manual", MANUAL + " p.27 low/high rate") for k, r in zip(axes, low_rate)}
    rates.update({k + "_expo": q(0.30, "1", source=EST + ", sport expo") for k in axes})
    sport = dict(aileron_expo=q(1.0 - rates["aileron"]["value"] * (1.0 - rates["aileron_expo"]["value"]),
                               "1", "derived", EST + ", Sport matches Normal centre slope (BG-04 method)"))
    controls = dict(surface_ids=donor["controls"]["surface_ids"], rates=dict(normal=rates, sport=sport),
                    max_throw={k: q(t, "deg", "derived", MANUAL + " p.27 high rate at the trailing edge, measured chord ("
                                    + GEO + ")") for k, t in zip(axes, throws)},
                    servo_full_throw_time=q(0.12, "s", source=EST + ", standard digital servo"))
    tank = dict(id="main_tank", fuel="gasoline_premix_40_1", liquid_inventory_id="fuel_flight",
                shell_inventory_id="fuel_tank", capacity=q(CAPACITY, "l", source=EST + ", model tank shell less walls"),
                unusable=q(0.01, "l"), pickup="felt_clunk", feed="pumped_diaphragm")
    probes, ids, components = crash_hull(donor, m)
    data = dict(format="openrc-aircraft v2", physical_identity_version=1, id=ID,
                description=("EXPERIMENTAL Mega Stick" + ("" if ID == "mega-stick" else ", " + SPEC["title"]) +
                             ". Ultra Stick 30cc-class airframe with a GP123 twin and 26x12 three-blade; "
                             "estimated mass, power and control response, not flight-validated."),
                convention_id="openrc-le-frd-v1",
                frames=dict(le_frame="positions in metres from the wing leading edge at the fuselage centreline: "
                                     "[x_aft, y_right, z_up]; z = 0 on the thrust line",
                            body="simulation body axes FRD about the CG: x forward = -x_aft, y right, z down = -z_up"),
                capabilities=dict(controls="conventional", gear="fixed_taildragger", propulsion_layout="single_tractor",
                                  energy="finite_liquid_fuel", damage="terminal_hull", flaps="not_simulated"),
                reference=ref, start=dict(level_speed=q(SPEED, "m/s")),
                balance=dict(plan_cg=q(cg, "m", "derived", EST + ", full tank first moments; empty tank at 115 mm by tail ballast"),
                             firewall=q([m["fuselage"]["front"], 0.0, 0.0], "m", "derived", GEO),
                             configuration="estimated-full-tank-v1", cg_tolerance=q(0.001, "m")),
                inventory=items, fuel_system=dict(tanks=[tank]),
                plausibility=dict(mass_range=q([7.5, 11.0 if ID == "mega-stick" else 12.5], "kg",
                                               source=EST + ", GP123 conversion of a 5.4-6.35 kg airframe"),
                                  inertia_reference=donor["plausibility"]["inertia_reference"]),
                crash_hull=q(probes, "m", "derived", AERO + ", Stik probes at geometric similarity and the 26 in disc"),
                crash_hull_ids=ids, crash_hull_components=components, controls=controls, aero=aero,
                propulsion=propulsion(m, cg, aero["surfaces"]), landing_gear=gear)
    validate_physical_identity(data)
    return data, wheels, dict(mass=mass, cg=cg, ballast=ballast)


def write(args):
    aircraft, registry, summary = build()
    # Aircraft JSON is stored with CRLF (.gitattributes); wheel profiles with LF.
    for path, obj, eol in ((OUT, aircraft, "\r\n"), (WHEELS, registry, "\n")):
        blob = (json.dumps(obj, indent=2, ensure_ascii=False, allow_nan=False) + "\n").replace("\n", eol).encode()
        if args.check:
            if not path.exists() or path.read_bytes() != blob:
                raise SystemExit("stale: " + str(path.relative_to(ROOT)))
        else:
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(blob)
        print(hashlib.sha256(blob).hexdigest(), path.relative_to(ROOT))
    print("%s: mass %.3f kg, full-tank CG %s, tail ballast %.3f kg"
          % (ID, summary["mass"], [round(v, 4) for v in summary["cg"]], summary["ballast"]))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true")
    parser.add_argument("--id", choices=sorted(AIRFRAMES), help="one airframe (default: every airframe with a geometry)")
    args = parser.parse_args()
    for airframe in [args.id] if args.id else AIRFRAMES:
        configure(airframe)
        if not GEOMETRY.is_file():
            continue
        write(args)


if __name__ == "__main__":
    main()
