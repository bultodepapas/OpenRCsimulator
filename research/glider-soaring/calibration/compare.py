#!/usr/bin/env python3
"""SG-03. Audit trainer mass properties and compare bench or steady-glide observations."""
import argparse
import hashlib
import itertools
import json
import math
import os
from pathlib import Path
import runpy
import subprocess
import sys
import tempfile
from types import SimpleNamespace

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
TRAINER = ROOT / "app/data/aircraft/glider/glider_trainer.json"
VALIDATION = ROOT / "research/validation"
weigh = SimpleNamespace(**runpy.run_path(str(VALIDATION / "weighing/reduce.py")))
swing = SimpleNamespace(**runpy.run_path(str(VALIDATION / "inertia/reduce.py")))
DATUM = "wing root LE, x forward, y right, m"
GRID = [(i / 2, 1.225) for i in range(12, 33)]


def integrate(boxes):
    # Two-point Gauss quadrature per dimension integrates quadratic moments exactly.
    points = []
    for box in boxes:
        mass, center, size = (box[key]["value"] for key in ("mass", "position", "size"))
        for signs in itertools.product((-1, 1), repeat=3):
            point = [x + s * length / math.sqrt(12) for x, s, length in zip(center, signs, size)]
            points.append((box["id"], mass / 8, point))
    total = math.fsum(m for _, m, _ in points)
    cg = [math.fsum(m * p[i] for _, m, p in points) / total for i in range(3)]
    moments = {}
    for name, mass, p in points:
        x, y, z = cg[0] - p[0], p[1] - cg[1], cg[2] - p[2]  # body FRD
        terms = (y*y + z*z, x*x + z*z, x*x + y*y, -x*y, -x*z, -y*z)
        item = moments.setdefault(name, [0.0] * 6)
        for i, term in enumerate(terms):
            item[i] += mass * term
    inertia = [math.fsum(axis) for axis in zip(*moments.values())]
    return total, cg, inertia, {name: row[1] for name, row in moments.items()}


def simulate(conditions):
    engine = subprocess.check_output([ROOT / "app/get-godot.sh"], text=True).strip()
    with tempfile.TemporaryDirectory() as directory:
        request, output = (Path(directory) / name for name in ("request.json", "output.json"))
        request.write_text(json.dumps(conditions, allow_nan=False))
        subprocess.run([sys.executable, ROOT / "tools/godot/run_checked.py", "--timeout", "90", "--",
                        engine, "--headless", "--path", ROOT / "app", "--audio-driver", "Dummy",
                        "--script", HERE / "polar.gd", "--", TRAINER, request, output],
                       check=True, stdout=sys.stderr, env=dict(os.environ, OPENRC_TELEMETRY_DISABLE="1"))
        return weigh.load(output.read_bytes())


def audit(model, raw):
    if model["aircraft_sha256"] != hashlib.sha256(raw).hexdigest():
        raise ValueError("aircraft changed during comparison")
    mass, cg, tensor, pitch = integrate(weigh.load(raw)["inventory"])
    expected = [mass, *cg, *tensor]
    actual = [model["mass_kg"], *model["cg_le_m"], *model["inertia_kg_m2"]]
    if len(actual) != len(expected) or any(abs(x - y) > 1e-12 for x, y in zip(actual, expected)):
        raise ValueError("runtime mass, CG or inertia disagrees with box quadrature")
    model["pitch_contributions_kg_m2"] = pitch


def bench(model, weighing, inertia):
    out = {}
    if weighing:
        result = json.loads(weigh.report(weighing))
        doc = result["input"]
        if doc["aircraft"] != "glider_trainer" or doc["datum"] != DATUM:
            raise ValueError("unexpected aircraft or weighing datum")
        x, y, _ = model["cg_le_m"]
        result["model_minus_observation"] = {
            k: value - result["results"][k]["value"]
            for k, value in (("mass", model["mass_kg"]), ("cg_x", -x), ("cg_y", y))}
        out["weighing"] = result
    if inertia:
        result = swing.reduce_bytes(inertia)
        for exp in result["experiments"]:
            if "plank" in exp:
                raise ValueError("run rig qualification separately")
            predicted = model["inertia_kg_m2"][("Ixx", "Iyy", "Izz").index(exp["axis"])]
            exp["model_minus_effective_kg_m2"] = predicted - exp["effective_cg_inertia"]["value"]
        out["swing"] = result
    return out


def observations(raw):
    doc = weigh.load(raw)
    weigh.fields(doc, ("format", "evidence", "configuration", "receipt", "runs"), "glides")
    weigh.text(doc["receipt"], "experiment receipt")
    if doc["format"] != "openrc-trainer-glides v1" or doc["evidence"] not in ("measured", "synthetic"):
        raise ValueError("unsupported glide format or evidence")
    if not isinstance(doc["runs"], list) or not doc["runs"]:
        raise ValueError("expected at least one flight")
    flights, groups, conditions = set(), {}, []
    units = {"tas": "m/s", "density": "kg/m3", "ground_down": "m/s", "air_down": "m/s"}
    for run in doc["runs"]:
        weigh.fields(run, ("flight", "group", "split", *units), "flight")
        flight, group, split = (weigh.text(run[k], k) for k in ("flight", "group", "split"))
        if split not in ("calibration", "development", "validation"):
            raise ValueError("unexpected flight split")
        if flight in flights or groups.setdefault(group, split) != split:
            raise ValueError("repeated flight or group leaks between splits")
        flights.add(flight)
        for k, unit in units.items():
            value, u = weigh.quantity(run[k], unit, k, doc["evidence"])
            if u <= 0 or (k in ("tas", "density") and value <= u):
                raise ValueError("positive uncertainties and positive TAS and density probes required")
            if doc["evidence"] == "measured" and run[k]["kind"] not in ("measured", "derived"):
                raise ValueError("measured flights require measured or derived observations")
        v, rho = run["tas"], run["density"]
        conditions.extend([(v["value"], rho["value"]),
                           *((v["value"] + s*v["u"], rho["value"]) for s in (-1, 1)),
                           *((v["value"], rho["value"] + s*rho["u"]) for s in (-1, 1))])
    return doc, conditions


def compare_flights(doc, predictions):
    for i, run in enumerate(doc["runs"]):
        nominal, v_lo, v_hi, rho_lo, rho_hi = predictions[5*i:5*i+5]
        run["predictions"] = [nominal, v_lo, v_hi, rho_lo, rho_hi]
        ground, air = run["ground_down"], run["air_down"]
        sink = ground["value"] - air["value"]
        run["observed_sink_m_s"] = sink
        if nominal["ok"]:
            run["model_minus_observation_m_s"] = nominal["sink_m_s"] - sink
        if all(row["ok"] for row in run["predictions"]):
            run["input_u_m_s"] = math.hypot(
                ground["u"], air["u"], (v_hi["sink_m_s"] - v_lo["sink_m_s"]) / 2,
                (rho_hi["sink_m_s"] - rho_lo["sink_m_s"]) / 2)


def check_configuration(inputs, raw):
    docs = [weigh.load(value) for value in inputs.values()]
    configuration = weigh.load(raw)["balance"]["configuration"]
    if docs:
        prefix = configuration + " / "
        specimen = weigh.text(docs[0]["configuration"], "configuration")
        if not specimen.startswith(prefix) or not specimen[len(prefix):].strip():
            raise ValueError(f"expected configuration '{prefix}<specimen ID>'")
        for d in docs:
            if d["configuration"] != specimen or d["evidence"] != docs[0]["evidence"]:
                raise ValueError("mixed evidence or configurations")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    for key in ("weighing", "swing", "glides"):
        parser.add_argument("--" + key, type=Path)
    args = parser.parse_args()
    raw = TRAINER.read_bytes()
    inputs = {k: path.read_bytes() for k, path in vars(args).items() if path}
    check_configuration(inputs, raw)
    glides, conditions = observations(inputs["glides"]) if args.glides else (None, [])
    model = simulate(GRID + conditions)
    if len(model["polar"]) != len(GRID) + len(conditions):
        raise ValueError("incomplete trim sweep")
    audit(model, raw)
    report = {"simulation": model, "compare_sha256": hashlib.sha256(Path(__file__).read_bytes()).hexdigest(),
              "polar_sha256": hashlib.sha256((HERE / "polar.gd").read_bytes()).hexdigest(),
              **bench(model, inputs.get("weighing"), inputs.get("swing"))}
    if glides:
        compare_flights(glides, model["polar"][len(GRID):])
        del model["polar"][len(GRID):]
        report["glides"] = glides
        report["glides_sha256"] = hashlib.sha256(inputs["glides"]).hexdigest()
    print(json.dumps(report, indent=2, allow_nan=False))


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, TypeError, KeyError, OverflowError, subprocess.CalledProcessError) as exc:
        sys.exit(f"trainer comparison failed: {exc}")
