#!/usr/bin/env python3
"""X8-13: writes the real manoeuvres as one JSON tape for replay.gd (local file; the data stay outside the repository).

Surface angles are the logged commands after the servo model and each manoeuvre's own delay from flight_id.py.

    python3 -I research/skywalker-x8/X8-13/export_tapes.py --data26 DIR --data24 DIR --out tapes.json
"""
import argparse
import json
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
import flight_id as fid  # noqa: E402


def main():
    ap = argparse.ArgumentParser()
    for name in ("--data26", "--data24", "--out"):
        ap.add_argument(name, required=True)
    a = ap.parse_args()
    fit_set = fid.load26(a.data26, {1, 2, 3})
    ax = fid.Axis(fit_set, "roll")
    c, _ = ax.best(ax.solve())
    tapes = []
    for group, ms in (("validation_2024", fid.load26(a.data26, {4, 5, 6, 7})), ("flight_2023", fid.load24(a.data24))):
        one = fid.Axis(ms, "roll", [c["Clp"]])
        v = np.array([c[n] for n in fid.LINEAR["roll"]])
        for m, d in zip(ms, one.cost(0, v).argmin(1)):
            u = np.interp(m.g - fid.DELAYS[d], m.g, m.log["da"])
            surface = fid.lfilter(fid.SERVO[0].flatten(), fid.SERVO[1], u - u[0]) + u[0]
            row = {k: np.round(m.log[k], 6).tolist() for k in ("p", "q", "r", "beta", "v")}
            tapes.append(dict(row, name=m.name, group=group, rho=m.rho, dt=fid.DT, da=np.round(surface, 6).tolist()))
    json.dump({"inertia": [fid.JX, fid.JY, fid.JZ, fid.JXZ], "tapes": tapes}, open(a.out, "w"))
    print("%d tapes, %.0f s of flight" % (len(tapes), sum(len(t["p"]) * fid.DT for t in tapes)))


if __name__ == "__main__":
    main()
