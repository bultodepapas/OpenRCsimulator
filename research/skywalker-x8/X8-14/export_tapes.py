#!/usr/bin/env python3
"""X8-14: writes the real longitudinal manoeuvres as one JSON tape for replay.gd (local file; the data stay outside the
repository). The elevator is the logged command after the servo model and each manoeuvre's own delay from pitch_id.py.

    python3 -I research/skywalker-x8/X8-14/export_tapes.py --data26 DIR --data24 DIR --out tapes.json
"""
import argparse
import json
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
import pitch_id as pid  # noqa: E402


def main():
    ap = argparse.ArgumentParser()
    for name in ("--data26", "--data24", "--out"):
        ap.add_argument(name, required=True)
    a = ap.parse_args()
    tapes = []
    for m in pid.load(a.data26, a.data24):
        _, d, moment = pid.residual(m, [pid.SETS["S05 2026 (this flight)"]])
        row = {k: np.round(m[k], 6).tolist() for k in ("p", "q", "r", "beta", "V", "phi", "theta", "az")}
        tapes.append(dict(row, name=m["name"], group=pid.group(m), mass=pid.MASS[m["year"]], rho=pid.RHO[m["year"]],
                          moment=float(moment), de=np.round(m["surf"][d], 6).tolist()))
    json.dump({"inertia": [pid.JX, pid.JY, pid.JZ, pid.JXZ], "dt": pid.DT, "tapes": tapes}, open(a.out, "w"))
    print("%d tapes, %.0f s of flight" % (len(tapes), sum(len(t["q"]) * pid.DT for t in tapes)))


if __name__ == "__main__":
    main()
