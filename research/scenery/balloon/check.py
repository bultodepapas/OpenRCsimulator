#!/usr/bin/env python3
"""Check lab CSVs and the offline study. No Godot runtime or network access."""
import argparse
import csv
import json
import math
from pathlib import Path
import re

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
HTML = HERE / "Balloon-Study.html"


def check(condition, reason):
    if not condition:
        raise ValueError(reason)


def bound_crosswind():
    # Signed bound for this particular authored exercise. See the proof in the report.
    config = json.loads((ROOT / "app/data/scenarios/gusty_crosswind_final_v1.json").read_text())
    wind = config["spatial_wind"]
    p = wind["profile"]
    t = wind["turbulence"]
    check(wind["format"] == "openrc-spatial-wind v1" and "traveling_band" not in wind
          and p["reference_from_deg"] == 0 and p["displacement_height_m"] == 0
          and not p["layers"] and p["surface_layer_top_agl_m"] == 80
          and p["free_air_join_height_m"] == 20 and "thermal" not in str(wind),
          "revisit the scenario assumptions")
    events = wind["gusts"]["events"]
    check(all(a["start_s"] + a["duration_s"] <= b["start_s"]
              for a, b in zip(events, events[1:])), "overlapping gusts")
    gust = max(0., *(a["amplitude_ned_mps"][0] for a in events))
    mode = 2 * t["rms_mps"] * math.sqrt(t["mode_count"])
    check(2 * t["max_wavelength_m"] <= 100, "wall taper in upper band")
    z0 = p["roughness_length_m"]
    log70 = p["reference_speed_mps"] * math.log(70/z0) / math.log(p["reference_height_agl_m"]/z0)
    free = -p["free_air_wind_ned_mps"][0]
    low = min(log70, free) - gust - mode * (1 + 1.875 / math.tau)
    high = free - gust - mode
    check(low > 0 and high > 0 and 111.85 / low < 90, "lateral rejection no longer proved")
    print(f"Southward lower bound from 70 m: {low:.5f} m/s, from 100 m: {high:.5f} m/s")
    print(f"First cylinder contact by {111.85/low:.3f} s or {111.85/high:.3f} s in upper band")


def verify_band():
    src = ROOT / "app/data/scenarios/traveling_crosswind_final_v1.json"
    config = json.loads(src.read_text())
    w = config["spatial_wind"]
    p = w["profile"]
    check(config["format"] == "openrc-weather v5" and w["format"] == "openrc-spatial-wind v3"
          and p["surface_layer_top_agl_m"] + p["free_air_join_height_m"] <= 105
          and p["free_air_wind_ned_mps"] == [-2.1, 0, 0] and not p["layers"]
          and w["identity"]["epoch_offset_s"] == 0 and w["turbulence"]["rms_mps"] == 0
          and not w["gusts"]["events"] and w["domain"]["ground_transition_height_m"] == 3
          and w["traveling_band"] == dict(law="traveling-transverse-c2-v1", normal_ne=[0, 1],
                                          origin_normal_m=-100, width_m=200, speed_mps=1, amplitude_mps=2),
          "review travelingBand() against updated scenario")


def load_grid(path):
    with path.open(newline="") as f:
        rows = list(csv.DictReader(f))
    result = []
    tally = [0, 0, 0, 0]
    labels = {}
    variants = ["base", "three_heights", "sink_drag", "heat_fit"]
    for source in rows:
        v = variants.index(source.pop("variant"))
        r = {k: float(x) for k, x in source.items()}
        check(all(map(math.isfinite, r.values())), "non-finite cell")
        key = (v, r["trigger_m"], r["cross_mps"], r["layer_delta_e_mps"], r["rho"], r["ambient_K"])
        check(key not in labels, "duplicate case")
        n = r["north_end_m"] - 520
        check(abs(n - r["cross_mps"]*3600) < 1e-4, "cross-track drift")
        limits = [420+r["west_min_m"], 420-r["east_max_m"], 120-abs(n),
                  r["height_min_m"]-70, 165-r["height_max_m"]]
        gap = min(min(limits[:3])-8.15, limits[3]-13.696, limits[4]-7.645)
        check(abs(gap-r["min_gap_m"]) < 2e-5, "inconsistent cylinder extent")
        center, hull, turns = min(limits) >= 0, gap > 0, r["turns"] >= 4
        check(center == (r["first_exit_s"] < 0) == r["contained"]
              and hull == (r["first_contact_s"] < 0) == r["cylinder_clear"]
              and (center and turns) == r["center_four_turns"], "case flags")
        if not center:
            check(0 <= r["first_contact_s"] <= r["first_exit_s"] <= 3600, "contact order")
        labels[key] = (center, center and turns, hull, hull and turns)
        tally = [a+b for a, b in zip(tally, labels[key])]
        result.append([v, int(r["trigger_m"]), r["cross_mps"], round(r["layer_delta_e_mps"]-1.5, 2),
                       r["rho"], int(r["turns"]), r["west_min_m"], r["east_max_m"], int(round(n)),
                       [r["height_min_m"], r["height_max_m"]], r["first_exit_s"], r["min_gap_m"],
                       r["first_contact_s"]])
    check(len(labels) == 600, "incomplete grid")
    print(path.name, tally)
    return result, labels, tally


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", type=Path)
    parser.add_argument("--refresh", action="store_true", help="replace only the generated data in the study")
    args = parser.parse_args()
    folder = args.directory
    bound_crosswind()
    verify_band()
    grids = [load_grid(folder / (name + ".csv")) for name in ("sweep", "slow", "fine")]
    check(grids[0][1] == grids[2][1], "20 and 40 Hz classification difference")
    check(grids[0][1].keys() == grids[1][1].keys(), "different test inputs")
    check(grids[0][2] == [255, 213, 243, 204] and grids[1][2] == [240, 201, 237, 201], "grid regression")
    with (folder/"trace.csv").open(newline="") as f:
        rows = [list(map(float, row)) for row in list(csv.reader(f))[1:]]
    check(len(rows) == 9601, "demo length")
    trace = [[round(r[3], 3), int(r[4]), round(r[5], 3), round(r[6], 3),
              round(math.hypot(r[10], r[11]), 4)] for r in rows[::5]]
    with (folder/"box.csv").open(newline="") as f:
        rows = [list(map(float, row)) for row in list(csv.reader(f))[1:]]
    check(len(rows) == 3601, "route length")
    box = [[round(r[1], 3), round(r[2], 3), round(r[3], 3), round(r[4], 3), int(r[6])] for r in rows]
    html = HTML.read_text(encoding="utf-8")
    for name, array in (("trace", trace), ("box", box), ("cases", grids[0][0]), ("slowCases", grids[1][0])):
        token = "const " + name + "="
        check(html.count(token) == 1, "missing or repeated " + name)
        before, rest = html.split(token)
        old, tail = rest.split(";", 1)
        if args.refresh:
            html = before + token + json.dumps(array, separators=(",", ":"), allow_nan=False) + ";" + tail
        else:
            check(json.loads(old) == array, "study mismatch for " + name)
    ids = re.findall(r' id="([^"]+)"', html)
    check(len(ids) == len(set(ids)) and set(re.findall(r"\$\('([^']+)'\)", html)) <= set(ids),
          "missing or duplicate HTML id")
    if args.refresh:
        HTML.write_text(html, encoding="utf-8")
    print("Study data refreshed" if args.refresh else "All four embedded arrays match")


if __name__ == "__main__":
    main()
