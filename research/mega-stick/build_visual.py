#!/usr/bin/env python3
"""MGS-03 / MGS-16: geometry, bindings and generated scripts for the Mega Stick runtime GLBs.

Reads each committed runtime GLB written by derive_low.py and its derivation report, measures
every articulated node's rest transform and the surfaces' chords from the GLB itself, and writes,
for the high wing and for every derived shape variant (VARIANTS below):

  assets/aircraft/mega-stick/geometry.json            (variants: .../variants/<id>/geometry.json)
  app/aircraft/mega_stick_geometry.gd                 (variants: mega_stick_<variant>_geometry.gd)
  assets/aircraft/mega-stick/model-bindings.json      (one family per airframe)

    python3 research/mega-stick/build_visual.py [--check]

Pure Python (no Blender): CI can run --check. Control ranges convert the HAN2365 manual's high-rate
throws (millimetres at the trailing edge) to degrees with the chord measured here.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import math
import struct
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
BINDINGS = ROOT / "assets/aircraft/mega-stick/model-bindings.json"
GENERATOR = "research/mega-stick/build_visual.py"
# Airframes in catalog order: (family / catalog ID, variant key, title). The high wing keeps its original paths.
VARIANTS = (
    ("mega-stick", "high_wing", "high-wing"),
    ("mega-stick-low-wing", "low_wing", "low-wing"),
    ("mega-stick-forward-sweep", "forward_sweep", "5° forward-swept low-wing"),
    ("mega-stick-aft-sweep", "aft_sweep", "7.5° aft-swept low-wing"),
    ("mega-stick-glider", "glider", "extended high-wing"),
    ("mega-stick-biplane", "biplane", "biplane"),
)
# Swept masters: degrees aft. Their pivots stayed spanwise, so the chord is measured across the swept hinge line instead
# (build_covering.gd turns the drawn surfaces about that same line).
SWEEP_DEG = {"forward_sweep": -5.0, "aft_sweep": 7.5}


def paths(family: str, variant: str) -> dict:
    """Where one airframe's inputs and outputs live."""
    base = family == "mega-stick"
    folder = ROOT / "assets/aircraft/mega-stick" / ("" if base else "variants/" + family)
    stem = "mega_stick" if base else "mega_stick_" + variant
    return {"glb": ROOT / "app/assets/aircraft/mega-stick" / (family + ".glb"),
            "res": "res://assets/aircraft/mega-stick/%s.glb" % family,
            "report": folder / "derive-low-report.json", "geometry": folder / "geometry.json",
            "script": ROOT / "app/aircraft" / (stem + "_geometry.gd"),
            "script_res": "res://aircraft/%s_geometry.gd" % stem, "alias": stem}
# HAN2365 manual p.27, high rate, millimetres at the trailing edge (docs/research/mega-stick/2026-12-17-evidence.md).
HIGH_RATE_MM = {"aileron": (68.0, 55.0), "elevator": (55.0, 55.0), "rudder": (70.0, 70.0), "flap": (55.0, 0.0)}
HINGES = {  # node: (role, kind, mesh group)
    "aileron_left_hinge": ("aileron_left", "aileron", "mesh_aileron_left"),
    "aileron_right_hinge": ("aileron_right", "aileron", "mesh_aileron_right"),
    "elevator_hinge": ("elevator", "elevator", "mesh_elevator"),
    "rudder_hinge": ("rudder", "rudder", "mesh_rudder"),
    "flap_left_hinge": ("flap_left", "flap", "mesh_flap_left"),
    "flap_right_hinge": ("flap_right", "flap", "mesh_flap_right"),
    # The biplane's upper wing (derive_low.py upper_prefix): same channels as the lower surfaces.
    "aileron_upper_left_hinge": ("aileron_left", "aileron", "mesh_aileron_upper_left"),
    "aileron_upper_right_hinge": ("aileron_right", "aileron", "mesh_aileron_upper_right"),
    "flap_upper_left_hinge": ("flap_left", "flap", "mesh_flap_upper_left"),
    "flap_upper_right_hinge": ("flap_right", "flap", "mesh_flap_upper_right"),
}
GEAR = (("left", "wheel_left_axle"), ("right", "wheel_right_axle"), ("tail", "tailwheel_axle"),
        ("steering", "tailwheel_steering"))
WRAPPERS = {"steering": "gear_steering"}  # the others are gear_<role>_wheel
SECTIONS = {"core", "wing_left", "wing_right", "wing_center", "horizontal_tail", "vertical_tail", "engine",
            "propeller", "gear", "canopy"}


def sha(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def read_glb(data: bytes):
    magic, version, total = struct.unpack_from("<4sII", data)
    if (magic, version, total) != (b"glTF", 2, len(data)):
        raise SystemExit("invalid GLB")
    length, kind = struct.unpack_from("<I4s", data, 12)
    if kind != b"JSON":
        raise SystemExit("GLB without JSON chunk")
    return json.loads(data[20:20 + length]), data[28 + length:]


def quat_basis(q):
    x, y, z, w = q
    n = math.sqrt(x * x + y * y + z * z + w * w)
    x, y, z, w = (v / n for v in (x, y, z, w))
    return {"x": [1 - 2 * (y * y + z * z), 2 * (x * y + z * w), 2 * (x * z - y * w)],
            "y": [2 * (x * y - z * w), 1 - 2 * (x * x + z * z), 2 * (y * z + x * w)],
            "z": [2 * (x * z + y * w), 2 * (y * z - x * w), 1 - 2 * (x * x + y * y)]}


def rotate(basis, v):
    return [basis["x"][i] * v[0] + basis["y"][i] * v[1] + basis["z"][i] * v[2] for i in range(3)]


def clean(v):
    return [0.0 if abs(c) < 5e-13 else round(c, 12) for c in v]


def build(family: str, variant: str, title: str):
    """One airframe: returns ([(path, bytes)], family binding)."""
    where = paths(family, variant)
    GLB, REPORT, GEOMETRY, SCRIPT = where["glb"], where["report"], where["geometry"], where["script"]
    glb = GLB.read_bytes()
    report = json.loads(REPORT.read_text(encoding="utf-8"))
    if report.get("variant", "high_wing") != variant:
        raise SystemExit(f"{REPORT}: report is for {report.get('variant')}, not {variant}")
    if report["glb_sha256"] != sha(glb):
        raise SystemExit("runtime GLB does not match its derivation report")
    doc, blob = read_glb(glb)
    nodes = doc["nodes"]
    parent = {c: i for i, n in enumerate(nodes) for c in n.get("children", [])}
    by_name = {}
    for i, node in enumerate(nodes):
        name = node.get("name", "")
        if name in by_name:
            raise SystemExit("duplicate node name " + name)
        by_name[name] = i
        if "matrix" in node or any(abs(s - 1.0) > 1e-6 for s in node.get("scale", [1, 1, 1])):
            raise SystemExit("node with matrix or scale: " + name)
        if "mesh" in node or node.get("extras", {}).get("articulation"):
            section = node.get("extras", {}).get("openrc_section")
            if section not in SECTIONS:
                raise SystemExit(f"{name}: missing or unsupported openrc_section {section!r}")
    roots = doc["scenes"][doc.get("scene", 0)]["nodes"]
    if [nodes[i].get("name") for i in roots] != ["MegaStick"]:
        raise SystemExit("expected one MegaStick root")

    def record(name, **extra):
        node = nodes[by_name[name]]
        return dict(node=name, parent=nodes[parent[by_name[name]]]["name"],
                    rest_translation=clean(node.get("translation", [0.0, 0.0, 0.0])),
                    rest_basis={k: clean(v) for k, v in quat_basis(node.get("rotation", [0.0, 0.0, 0.0, 1.0])).items()},
                    **extra)

    def mesh_bounds(name):
        """Bounds of a mesh node's vertices in its parent hinge frame (glTF accessor min/max)."""
        node = nodes[by_name[name]]
        lows, highs = [], []
        for primitive in doc["meshes"][node["mesh"]]["primitives"]:
            accessor = doc["accessors"][primitive["attributes"]["POSITION"]]
            lows.append(accessor["min"])
            highs.append(accessor["max"])
        low = [min(v[i] for v in lows) for i in range(3)]
        high = [max(v[i] for v in highs) for i in range(3)]
        basis = quat_basis(node.get("rotation", [0.0, 0.0, 0.0, 1.0]))
        offset = node.get("translation", [0.0, 0.0, 0.0])
        corners = [rotate(basis, [low[0] if a else high[0], low[1] if b else high[1], low[2] if c else high[2]])
                   for a in (0, 1) for b in (0, 1) for c in (0, 1)]
        return [[min(p[i] + offset[i] for p in corners) for i in range(3)],
                [max(p[i] + offset[i] for p in corners) for i in range(3)]]

    def swept_chord(name, sweep_deg):
        """Extent of a wing surface across a hinge line swept by sweep_deg, from its vertices in the model frame."""
        points = []
        for primitive in doc["meshes"][nodes[by_name[name]]["mesh"]]["primitives"]:
            accessor = doc["accessors"][primitive["attributes"]["POSITION"]]
            view = doc["bufferViews"][accessor["bufferView"]]
            start, stride = view.get("byteOffset", 0) + accessor.get("byteOffset", 0), view.get("byteStride", 12)
            points += [list(struct.unpack_from("<3f", blob, start + i * stride)) for i in range(accessor["count"])]
        points = to_model(name, points)
        slope = math.tan(math.radians(sweep_deg)) * math.copysign(1.0, sum(p[0] for p in points))
        aft = [p[2] - p[0] * slope for p in points]
        return (max(aft) - min(aft)) * math.cos(math.radians(sweep_deg))

    def to_model(name, points):
        """Compose the node transforms up to the root."""
        index = by_name[name]
        while True:
            current = nodes[index]
            basis = quat_basis(current.get("rotation", [0.0, 0.0, 0.0, 1.0]))
            offset = current.get("translation", [0.0, 0.0, 0.0])
            points = [[a + b for a, b in zip(rotate(basis, p), offset)] for p in points]
            if index not in parent:
                return points
            index = parent[index]

    def model_bounds(name):
        """Bounds of a mesh node in the model frame."""
        node = nodes[by_name[name]]
        lows, highs = [], []
        for primitive in doc["meshes"][node["mesh"]]["primitives"]:
            accessor = doc["accessors"][primitive["attributes"]["POSITION"]]
            lows.append(accessor["min"])
            highs.append(accessor["max"])
        low = [min(v[i] for v in lows) for i in range(3)]
        high = [max(v[i] for v in highs) for i in range(3)]
        points = to_model(name, [[low[0] if a else high[0], low[1] if b else high[1], low[2] if c else high[2]]
                                 for a in (0, 1) for b in (0, 1) for c in (0, 1)])
        return {"min": [round(min(p[i] for p in points), 6) for i in range(3)],
                "max": [round(max(p[i] for p in points), 6) for i in range(3)]}

    articulations = {}
    for name, (role, kind, mesh) in HINGES.items():
        if name not in by_name:
            continue
        low, high = mesh_bounds(mesh)
        # The hinge frame's local Y/Z span the chord plane; the chord is the surface's extent
        # perpendicular to the hinge axis (local X).
        chord = max(abs(low[2]), abs(high[2]), abs(low[1]), abs(high[1]))
        swept = SWEEP_DEG.get(variant) if kind in ("aileron", "flap") else None
        if swept:
            chord = swept_chord(mesh, swept)
        up_mm, down_mm = HIGH_RATE_MM[kind]
        travel = [-round(math.degrees(math.asin(min(1.0, down_mm / 1000 / chord))), 1),
                  round(math.degrees(math.asin(min(1.0, up_mm / 1000 / chord))), 1)]
        positive = report["hinges"][name]["positive"]
        if kind == "flap":
            travel = [0.0, round(math.degrees(math.asin(min(1.0, up_mm / 1000 / chord))), 1)]
        articulations[name] = record(name, range_deg=travel, app_sign=1, positive=positive,
                                     chord_m=round(chord, 5),
                                     range_source="HAN2365 manual p.27 high-rate throw at the trailing edge, "
                                                  "converted with the chord measured from the runtime mesh"
                                                  + (f", across the hinge line swept {swept:g} deg" if swept else ""))
    articulations["propeller_spin"] = record("propeller_spin", positive="CCW viewed from the nose; +X of thrust_frame")
    for _, node in GEAR:
        articulations[node] = record(node)
    # The axle's rest pose sits in the steering pivot's frame; contact data needs it in the model's.
    articulations["tailwheel_axle"]["model_translation"] = clean(report["tailwheel_axle_m"])
    thrust = record("thrust_frame", spin_node="propeller_spin",
                    propeller_diameter={"value": round(report["propeller_diameter_m"], 5), "unit": "m",
                                        "kind": "manual",
                                        "source": "26x12 three-blade (GP123 manual p.5), owner decision MGS-D3; "
                                                  "drawn blade scaled about the hub"})
    hub_y = thrust["rest_translation"][1]
    spans = [mesh_bounds(m) for m in ("mesh_wing_left", "mesh_wing_right") if m in by_name]
    span = max(b[1][0] for b in spans) - min(b[0][0] for b in spans)
    data = {
        "schema": "openrc-mega-stick-geometry v1",
        "revision": "low-v1-" + sha(glb)[:12],
        "catalog_id": family,
        "source_alias": where["alias"],
        "status": f"Experimental Low tier derived from the owner's Ultra Stick {title} master",
        "generator": GENERATOR,
        "inputs": {"master_sha256": report["master_sha256"], "deriver": report["generator"],
                   "glb": str(GLB.relative_to(ROOT)), "glb_sha256": sha(glb),
                   "report": str(REPORT.relative_to(ROOT)), "report_sha256": sha(REPORT.read_bytes())},
        "units": "m",
        "axes": {"nose": "-Z", "right": "+X", "up": "+Y"},
        "datum": {"position": [0.0, 0.0, 0.0], "definition": report["datum_definition"],
                  "contract_frame": f"[x_aft, y_right, z_up] = [z_model, x_model, y_model - ({hub_y})]; "
                                    "structural z = 0 is thrust height"},
        "dimensions": {"span_m": round(span, 5), "unit_scale_m": report["unit_m"],
                       "ground_attitude_deg": round(report["ground_attitude_deg"], 6)},
        "articulations": articulations,
        "thrust": thrust,
        "landmarks": {"nose_spinner_tip": {
            "model_m": [thrust["rest_translation"][0], thrust["rest_translation"][1],
                        model_bounds("mesh_spinner")["min"][2]],
            "source": "foremost spinner point on the hub axis; the spinner turns about that axis"}},
        "wheels": {k: {"radius_m": round(v, 5)} for k, v in sorted(report["wheel_radius_m"].items())},
        "mesh_bounds": {n.get("name"): model_bounds(n.get("name")) for n in nodes if "mesh" in n},
        "triangles": report["triangles"],
        "limits": [
            "Low tier only: voxel-remeshed airframe skin with baked colour, decimated mechanisms; no interior.",
            "Source parts named Izq/Babor sit on the pilot's right; sides here follow geometry.",
            "Control ranges convert manual throws with measured chords; no clearance sweep yet.",
            f"MGS-D3: drawn 23 in propeller scaled to 26 in and main gear stretched {report.get('gear_raise_m', 0.07) * 1000:.0f} mm "
            "in the derived mesh.",
        ] + ([f"MGS-16: the wing-mounted main legs moved {report['gear_shift_forward_m'] * 1000:.0f} mm forward so the "
              "wheels stand ahead of the CG (drawn behind it)."] if report.get("gear_shift_forward_m") else [])
          + ([f"MGS-16: the legs raked {report['gear_rake_forward_m'] * 1000:.0f} mm forward at the axle, wheels ahead "
              "of the CG (MGS-16 nose-over and ground-loop sweep)."] if report.get("gear_rake_forward_m") else []),
    }
    if report.get("gear_shift_forward_m"):
        data["dimensions"]["gear_shift_forward_m"] = round(report["gear_shift_forward_m"], 5)
    json_bytes = (json.dumps(data, ensure_ascii=False, indent=2) + "\n").encode()
    script = ("# Generated by " + GENERATOR + "; do not edit.\nextends RefCounted\n\nconst DATA := "
              + json.dumps(data, ensure_ascii=False, indent="\t") + "\n").encode()
    controls = {}
    for name, (role, _, _) in HINGES.items():
        if name not in articulations:
            continue
        hinge = {"key": role if "_upper_" not in name else name[:-len("_hinge")], "node": name,
                 "source": "geometry_articulation", "geometry_ref": "articulations." + name}
        entry = controls.setdefault(role, {"visual_only": role.startswith("flap"), "hinges": []})
        entry["hinges"].append(hinge)
    binding = {
        "family_id": family, "builder": {"script": "res://aircraft/imported_model.gd", "adapter": "imported_glb"},
        "geometry": {"script": where["script_res"], "source": str(GEOMETRY.relative_to(ROOT)),
                     "revision_path": "revision", "identity_path": "catalog_id",
                     "datum": {"model_z_le": {"value": 0}, "model_y_thrust": {"value": hub_y}}},
        "asset": {"kind": "imported_glb", "path": where["res"], "identity_path": "source_alias"},
        "bindings": {"controls": controls,
                     "rotor": {"present": True, "node": "propeller", "spin_node": "propeller_spin",
                               "diameter": {"path": "thrust.propeller_diameter.value"}, "source": "geometry_articulation",
                               "geometry_ref": "articulations.propeller_spin"},
                     "gear": {"keys": {role: role for role, _ in GEAR}},
                     "crash": {"provider": "gltf_extras", "metadata_script": "", "asset_node": ""}},
        "authoring_sources": [],
        "construction": {"version": 1, "hinge_axis": "+X",
                         "rotor": {"frame_node": "thrust_frame", "geometry_ref": "thrust", "axis": "+X"},
                         "gear": [{"role": role, "node": node, "wrapper": WRAPPERS.get(role, "gear_" + role + "_wheel"),
                                   "geometry_ref": "articulations." + node} for role, node in GEAR],
                         "material_grow": []}}
    return [(GEOMETRY, json_bytes), (SCRIPT, script)], binding, data["revision"]


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    outputs, families, revisions = [], [], []
    for family, variant, title in VARIANTS:
        if family != "mega-stick" and not paths(family, variant)["report"].is_file():
            continue  # a variant joins once its Low tier is derived and committed
        files, binding, revision = build(family, variant, title)
        outputs += files
        families.append(binding)
        revisions.append(revision)
    bindings = {"schema": "openrc-aircraft-model-bindings", "version": 2, "families": families}
    bindings_bytes = (json.dumps(bindings, ensure_ascii=False, indent=2) + "\n").encode()
    for path, content in outputs + [(BINDINGS, bindings_bytes)]:
        if args.check:
            if not path.is_file() or path.read_bytes() != content:
                raise SystemExit("stale output: " + str(path.relative_to(ROOT)))
        else:
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(content)
    print("build_visual", "checked" if args.check else "wrote", ", ".join(revisions))


if __name__ == "__main__":
    main()
