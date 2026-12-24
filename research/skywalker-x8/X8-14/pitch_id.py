#!/usr/bin/env python3
"""X8-14: pitch identification of the real Skywalker X8 from NTNU's raw flight manoeuvres.

Question: does the simulator pitch like the real aircraft for a known elevon deflection? Output error on two signals the
aircraft measured directly, the pitch gyro and the normal accelerometer. Angle of attack and pitch rate are integrated
together; airspeed, attitude, sideslip and the lateral rates come from the log. The logged angle of attack is not used:
it is an EKF estimate that moves with the unmeasured vertical wind.

Per manoeuvre, two nuisances: a constant pitching moment (that build's trim, solved exactly because the response is
linear in it) and the command delay (scanned, as in X8-13). Uncertainty: bootstrap over whole manoeuvres.

Data as in X8-13: 2024 flight, IDs 1-3 fit and 4+ validate (authors' split); 2023 flight never used in the fit.

    python3 -I research/skywalker-x8/X8-14/pitch_id.py --data26 DIR --data24 DIR [--out report.json]
"""
import argparse
import csv
import glob
import json
import math
import os

import numpy as np
from scipy.signal import cont2discrete, lfilter

S, C, G = 0.75, 0.75 / 2.10, 9.8218
JX, JY, JZ, JXZ = 0.335, 0.140, 0.400, 0.029   # S12 Table 6.1
MASS = {"2024": 3.73, "2023": 3.364}           # the two deposits' own flying masses
RHO = {"2024": 1.2133, "2023": 1.23}
DT, SAMPLE = 0.01, 5
SERVO = cont2discrete(([100.0 ** 2], [1.0, 2 * 0.707 * 100.0, 100.0 ** 2]), DT, method="zoh")
DELAYS = np.arange(0.0, 0.205, 0.01)
SIGMA_Q, SIGMA_AZ = math.radians(4.0), 0.8     # residual scale of each signal in the fitted model
NAMES = ["CLa", "CLde", "Cma", "Cmq", "Cmde"]
CL0, CLQ = 0.1523, 0.4476                      # CL0 only shifts the integrated angle of attack; CLq is not observable here

SETS = {
    "S05 2026 (this flight)": [4.3993, 0.5011, -0.3307, -0.8042, -0.2316],
    "simulator, linear coefficients": [4.3993, 0.5011, -0.3333, -0.8171, -0.2335],
}


def load(data26, data24):
    out = []
    for path in sorted(glob.glob(os.path.join(data26, "**", "clean_19_11_2024", "lon_*.csv"), recursive=True)):
        rows = list(csv.reader(open(path, encoding="utf-8")))
        d = np.array([[float(x) for x in row] for row in rows[1:]])
        c = {k: d[:, i] for i, k in enumerate(rows[0])}
        out.append(pack(os.path.basename(path)[:-4], "2024", c["TIME"], de=c["elevator"], da=c["aileron"], q=c["q"], p=c["p"], r=c["r"],
                        V=c["Va_EKF_CG"], beta=c["beta"], phi=c["phi"], theta=c["theta"], az=c["az_cg"], alpha=c["alpha"]))
    for path in sorted(glob.glob(os.path.join(data24, "**", "longitudinal_*.csv"), recursive=True)):
        d = np.array([[float(x) for x in row] for row in csv.reader(open(path, encoding="utf-8"))])
        # Column 29 (IndicatedSpeed) is the airspeed; the one named TrueSpeed equals the ground speed.
        out.append(pack(os.path.basename(path)[:-4], "2023", d[:, 0], de=d[:, 1], da=d[:, 2], q=d[:, 8], p=d[:, 7], r=d[:, 9],
                        V=d[:, 28], beta=d[:, 26], phi=d[:, 10], theta=d[:, 11], az=d[:, 6], alpha=d[:, 25]))
    return out


def pack(name, year, t, **log):
    t = t - t[0]
    n = (int(t[-1] / DT) // SAMPLE) * SAMPLE + 1
    g = np.arange(n) * DT
    m = {k: np.interp(g, t, v) for k, v in log.items()}
    m.update(name=name, year=year, n=n, g=g)
    return m


def group(m):
    if m["year"] == "2023":
        return "flight_2023"
    return "fit_2024" if int(m["name"].rsplit("_", 1)[1]) <= 3 else "validation_2024"


def surfaces(m):
    """Servo-filtered elevator [delay][time]."""
    out = []
    for d in DELAYS:
        u = np.interp(m["g"] - d, m["g"], m["de"])
        out.append(lfilter(SERVO[0].flatten(), SERVO[1], u - u[0]) + u[0])
    return np.array(out)


def fly(m, params):
    """Responses [param][delay][sample][2 signals][known part, unit pitching moment] (midpoint integration)."""
    P = np.atleast_2d(np.asarray(params, float))
    cla, clde, cma, cmq, cmde = (P[:, i, None] for i in range(5))
    de = m.setdefault("surf", surfaces(m))
    mass, rho = MASS[m["year"]], RHO[m["year"]]
    v = m["V"] * np.sin(m["beta"])
    qsm = 0.5 * rho * m["V"] ** 2 * S / mass
    qsj = 0.5 * rho * m["V"] ** 2 * S * C / JY
    h = C / (2 * m["V"])
    grav = G * np.cos(m["theta"]) * np.cos(m["phi"]) - m["p"] * v
    couple = ((JZ - JX) * m["p"] * m["r"] - JXZ * (m["p"] ** 2 - m["r"] ** 2)) / JY
    ns = (m["n"] - 1) // SAMPLE + 1
    out = np.empty((len(P), len(DELAYS), ns, 2, 2))
    # start in the logged state: angle of attack from the measured normal force, pitch rate from the gyro
    a = np.zeros((len(P), len(DELAYS), 2))
    q = np.zeros_like(a)
    q[..., 0] = m["q"][0]
    a[..., 0] = (-np.mean(m["az"][:SAMPLE]) / qsm[0] - CL0 - CLQ * h[0] * m["q"][0] - clde * de[None, :, 0]) / cla
    one = np.array([1.0, 0.0])
    unit = np.array([0.0, 1.0])

    def rates(i0, i1, a, q):
        f = lambda x: 0.5 * (x[i0] + x[i1])
        e = 0.5 * (de[:, i0] + de[:, i1])[None, :, None] * one
        cn = CL0 * one + cla[..., None] * a + CLQ * f(h) * q + clde[..., None] * e
        cm = cma[..., None] * a + cmq[..., None] * f(h) * q + cmde[..., None] * e + unit
        return q + (f(grav) * one - f(qsm) * cn) / f(m["V"]), f(qsj) * cm + f(couple) * one, cn

    for i in range(m["n"]):
        if i % SAMPLE == 0:
            _, _, cn = rates(i, i, a, q)
            out[:, :, i // SAMPLE, 0] = q
            out[:, :, i // SAMPLE, 1] = -qsm[i] * cn
        if i == m["n"] - 1:
            break
        da, dq, _ = rates(i, i, a, q)
        da, dq, _ = rates(i, i + 1, a + 0.5 * DT * da, q + 0.5 * DT * dq)
        a, q = a + DT * da, q + DT * dq
    return out


def residual(m, params, delay=None):
    """Weighted residuals of every parameter row at the best delay of the first row, constant moment solved exactly."""
    r = fly(m, params)
    y = np.stack([m["q"][::SAMPLE], m["az"][::SAMPLE]], 1)
    w = np.array([1 / SIGMA_Q, 1 / SIGMA_AZ])
    e = ((y - r[..., 0]) * w).reshape(len(r), len(DELAYS), -1)
    u = (r[..., 1] * w).reshape(e.shape)
    b = (e * u).sum(-1) / (u * u).sum(-1)
    e = e - b[..., None] * u
    d = int((e[0] ** 2).sum(-1).argmin()) if delay is None else delay
    return e[:, d], d, b[0, d]


def fit(ms, start=(4.4, 0.5, -0.33, -0.8, -0.23), iterations=12):
    """Gauss-Newton with one shared parameter vector; returns it with each manoeuvre's normal equations."""
    x = np.array(start, float)
    step = np.array([0.05, 0.02, 0.005, 0.02, 0.005])
    for _ in range(iterations):
        A, B = [], []
        for m in ms:
            e, _, _ = residual(m, np.vstack([x, x + np.diag(step)]))
            J = (e[1:] - e[0]) / step[:, None]
            A.append(J @ J.T)
            B.append(J @ e[0])
        dx = -np.linalg.solve(sum(A), sum(B))
        x = x + dx
        if (np.abs(dx) < 1e-4 * np.maximum(1e-1, np.abs(x))).all():
            break
    return x, np.array(A), np.array(B)


def score(ms, params):
    qy, qe, ay, ae, gq, delays = [], [], [], [], [], []
    for m in ms:
        e, d, _ = residual(m, [params])
        e = e[0].reshape(-1, 2) * [SIGMA_Q, SIGMA_AZ]
        q, a = m["q"][::SAMPLE], m["az"][::SAMPLE]
        qy.append(q); ay.append(a); qe.append(e[:, 0]); ae.append(e[:, 1]); delays.append(DELAYS[d])
    qy, qe, ay, ae = map(np.concatenate, (qy, qe, ay, ae))
    r2 = lambda y, e: 1 - (e @ e) / ((y - y.mean()) @ (y - y.mean()))
    gain = lambda y, e: ((y - e) - (y - e).mean()) @ (y - y.mean()) / ((y - y.mean()) @ (y - y.mean()))
    return {"q_R2": round(r2(qy, qe), 3), "q_gain": round(gain(qy, qe), 3), "q_rms_dps": round(math.degrees(np.sqrt(np.mean(qe ** 2))), 2),
            "az_R2": round(r2(ay, ae), 3), "az_gain": round(gain(ay, ae), 3), "az_rms": round(float(np.sqrt(np.mean(ae ** 2))), 2),
            "delay_s": round(float(np.mean(delays)), 3)}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--data26", required=True)
    ap.add_argument("--data24", required=True)
    ap.add_argument("--out")
    a = ap.parse_args()
    ms = load(a.data26, a.data24)
    groups = {g: [m for m in ms if group(m) == g] for g in ("fit_2024", "validation_2024", "flight_2023")}
    print({g: len(v) for g, v in groups.items()})
    x, A, B = fit(groups["fit_2024"])
    # Bootstrap by one Gauss-Newton step from the optimum with resampled manoeuvre weights.
    rng, n = np.random.default_rng(14), len(A)
    draws = []
    for _ in range(400):
        w = np.bincount(rng.integers(0, n, n), minlength=n).astype(float)
        draws.append(x - np.linalg.solve(np.tensordot(w, A, 1), w @ B))
    low, high = np.percentile(draws, [5, 95], axis=0)
    report = {"fit": dict(zip(NAMES, x)), "p05": dict(zip(NAMES, low)), "p95": dict(zip(NAMES, high)), "scores": {}}
    for i, k in enumerate(NAMES):
        print("  %-5s %+.4f  [%+.4f, %+.4f]" % (k, x[i], low[i], high[i]))
    own, _, _ = fit(groups["flight_2023"])
    report["fit_2023_alone"] = dict(zip(NAMES, own))
    print("  2023 alone", {k: round(float(v), 3) for k, v in zip(NAMES, own)})
    for name, p in list(SETS.items()) + [("X8-14 fit", x)]:
        report["scores"][name] = {g: score(v, p) for g, v in groups.items()}
        for g, s in report["scores"][name].items():
            print("%-32s %-16s %s" % (name, g, s))
    if a.out:
        json.dump(report, open(a.out, "w"), indent=1, default=float)


if __name__ == "__main__":
    main()
