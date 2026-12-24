#!/usr/bin/env python3
"""X8-13: roll and yaw identification of the real Skywalker X8 from NTNU's raw flight manoeuvres.

Question: how fast does the real aircraft roll for a known elevon deflection, and which published or simulated
coefficient set reproduces it? One axis at a time: the simulated rate is integrated from the logged elevon commands
and compared with the gyro (output error). The other axis' rate, sideslip, pitch rate and airspeed come from the log.

For a fixed damping coefficient and command delay the response is linear in every other coefficient. So the damping
and the delay are scanned on a grid and the rest is an exact least-squares solution: there are no local minima. The
delay matters because it is as long as the roll time constant; it is solved per manoeuvre, since the companion computer
that logged the commands and the autopilot that logged the gyro are different clocks. Uncertainty: bootstrap over
whole manoeuvres.

Data (DataverseNO, not redistributed; docs/research/skywalker-x8/X8-01/sources.json S09, S10):
  2024 flight doi:10.18710/NNHVBP, 30 clean lateral manoeuvres (19 Nov 2024). IDs 1-3 fit, 4+ validate (authors' split)
  2023 flight doi:10.18710/U4TLYV, 8 lateral manoeuvres (8 May 2023, another IMU): never used in the fit

    python3 -I research/skywalker-x8/X8-13/flight_id.py --data26 DIR --data24 DIR [--out report.json]    (about 30 s)
"""
import argparse
import csv
import glob
import json
import math
import os

import numpy as np
from scipy.signal import cont2discrete, lfilter

S, B = 0.75, 2.10
JX, JY, JZ, JXZ = 0.335, 0.140, 0.400, 0.029   # bifilar, S12 Table 6.1 (the dataset's own parameters)
DT, SAMPLE = 0.01, 5                           # integration step (s); scored every 5th step = the 20 Hz log rate
SERVO_WN, SERVO_Z = 100.0, 0.707               # S05 Table 5
SERVO = cont2discrete(([SERVO_WN ** 2], [1.0, 2 * SERVO_Z * SERVO_WN, SERVO_WN ** 2]), DT, method="zoh")
DELAYS = np.arange(0.0, 0.205, 0.01)
DAMPING = {"roll": np.arange(-0.70, -0.095, 0.02), "yaw": np.arange(-0.30, 0.001, 0.01)}
LINEAR = {"roll": ["Clda", "Clb", "Clr", "Cl0"], "yaw": ["Cnda", "Cnb", "Cnp", "Cn0"]}
DAMP = {"roll": "Clp", "yaw": "Cnr"}

# Lateral sets about the CG; delta_a = (left - right)/2, trailing edge down positive.
SETS = {
    "S05 2026 (this flight)": dict(Clb=-0.0644, Clp=-0.2124, Clr=0.1135, Clda=0.0865, Cnb=0.0198, Cnp=-0.0204, Cnr=-0.1069, Cnda=-0.0043),
    "S01 tunnel + XFLR5": dict(Clb=-0.0849, Clp=-0.4042, Clr=0.0555, Clda=0.1202, Cnb=0.0283, Cnp=0.0044, Cnr=-0.0120, Cnda=-0.0034),
    "simulator before X8-13": dict(Clb=-0.0644, Clp=-0.4208, Clr=0.1135, Clda=0.0865, Cnb=0.0198, Cnp=-0.0204, Cnr=-0.1069, Cnda=-0.0043),
}


class Manoeuvre:
    def __init__(self, name, t, rho, **log):
        self.name, t = name, t - t[0]
        n = (int(t[-1] / DT) // SAMPLE) * SAMPLE + 1
        self.g = np.arange(n) * DT
        self.log = {k: np.interp(self.g, t, v) for k, v in log.items()}
        self.rho = rho


def load26(folder, ids):
    out = []
    for path in sorted(glob.glob(os.path.join(folder, "**", "clean_19_11_2024", "lat_*.csv"), recursive=True)):
        if int(path.rsplit("_", 1)[1][:-4]) in ids:
            rows = list(csv.reader(open(path, encoding="utf-8")))
            d = np.array([[float(x) for x in row] for row in rows[1:]])
            c = {k: d[:, i] for i, k in enumerate(rows[0])}
            out.append(Manoeuvre(os.path.basename(path)[:-4], c["TIME"], 1.2133, p=c["p"], q=c["q"], r=c["r"],
                                 beta=c["beta"], v=c["Va_EKF_CG"], da=c["aileron"]))
    return out


def load24(folder):
    """The airspeed is IndicatedSpeed (column 29). The column named TrueSpeed equals the ground speed."""
    out = []
    for path in sorted(glob.glob(os.path.join(folder, "**", "lateral_*.csv"), recursive=True)):
        d = np.array([[float(x) for x in row] for row in csv.reader(open(path, encoding="utf-8"))])
        out.append(Manoeuvre(os.path.basename(path)[:-4], d[:, 0], 1.23, p=d[:, 7], q=d[:, 8], r=d[:, 9],
                             beta=d[:, 26], v=d[:, 28], da=d[:, 2]))
    return out


def responses(m, axis, damping):
    """Rate responses at the log rate, [damping][sample][column]: columns are the unit responses to the linear
    coefficients (surface once per delay, first), and the known part (initial rate, inertia coupling) last.

    Roll: Jx p' - Jxz r' = L + Jxz p q - (Jz - Jy) q r. The state x = p - (Jxz/Jx) r removes the logged r'."""
    g, z = m.g, m.log
    qsb = 0.5 * m.rho * z["v"] ** 2 * S * B
    h = B / (2 * z["v"])
    if axis == "roll":
        own, other, j = z["p"], z["r"], JX
        gyro = JXZ * z["p"] * z["q"] - (JZ - JY) * z["q"] * z["r"]
    else:
        own, other, j = z["r"], z["p"], JZ
        gyro = -JXZ * z["q"] * z["r"] - (JY - JX) * z["p"] * z["q"]
    k = JXZ / j
    surf = [lfilter(SERVO[0].flatten(), SERVO[1], u - u[0]) + u[0]
            for u in (np.interp(g - d, g, z["da"]) for d in DELAYS)]
    forcing = np.stack([qsb * y / j for y in surf + [z["beta"], h * other, np.ones_like(g)]] + [gyro / j], 1)
    n, cols = forcing.shape
    mid = lambda y: 0.5 * (y[:-1] + y[1:])
    f, a, o = mid(forcing), mid(qsb * h / j)[:, None] * damping[None], mid(other)
    x = np.zeros((len(damping), cols))
    x[:, -1] = own[0] - k * other[0]
    out = np.empty((len(damping), (n - 1) // SAMPLE + 1, cols))
    out[:, 0] = x
    for i in range(n - 1):
        lam = a[i][:, None]
        drive = np.broadcast_to(f[i], x.shape).copy()
        drive[:, -1] += lam[:, 0] * k * o[i]              # damping acts on the whole rate, x + k * other
        e = np.exp(lam * DT)
        x = x * e + drive * (np.where(np.abs(lam) > 1e-9, (e - 1) / np.where(lam == 0, 1, lam), DT))
        if (i + 1) % SAMPLE == 0:
            out[:, (i + 1) // SAMPLE] = x
    out[:, :, -1] += k * other[::SAMPLE]
    return out, own[::SAMPLE]


class Axis:
    """Per manoeuvre, damping value and delay: the normal equations. Everything after this is algebra."""

    def __init__(self, ms, axis, damping=None):
        self.axis, self.ms = axis, ms
        self.damping = DAMPING[axis] if damping is None else np.array(damping, float)
        nd = len(DELAYS)
        self.xx = np.empty((len(self.damping), len(ms), nd, 4, 4))
        self.xy, self.yy = np.empty(self.xx.shape[:-1]), np.empty(self.xx.shape[:2])
        self.keep = []
        for j, m in enumerate(ms):
            r, y = responses(m, axis, self.damping)
            self.keep.append((r, y))
            e = y - r[:, :, -1]
            self.yy[:, j] = (e ** 2).sum(1)
            for d in range(nd):
                x = r[:, :, [d, nd, nd + 1, nd + 2]]
                self.xx[:, j, d] = np.einsum("asi,ask->aik", x, x)
                self.xy[:, j, d] = np.einsum("asi,as->ai", x, e)

    def cost(self, a, c):
        """[manoeuvre][delay] squared error of coefficient vector c at damping index a."""
        return self.yy[a][:, None] - 2 * self.xy[a] @ c + np.einsum("i,jdik,k->jd", c, self.xx[a], c)

    def solve(self, weight=None, delays=None):
        """Best linear coefficients for every damping value: alternates the exact solution and the delays."""
        w = np.ones(len(self.ms)) if weight is None else weight
        rows = []
        for a in range(len(self.damping)):
            d = np.full(len(self.ms), 12) if delays is None else delays
            for _ in range(20):
                pick = np.arange(len(self.ms)), d
                c = np.linalg.solve(np.tensordot(w, self.xx[a][pick], 1), w @ self.xy[a][pick])
                cost = self.cost(a, c)
                new = cost.argmin(1) if delays is None else d
                if (new == d).all():
                    break
                d = new
            rows.append((float(w @ cost[np.arange(len(d)), d]), c, d))
        return rows

    def best(self, rows):
        """Damping at the parabola through the three lowest grid costs, linear terms interpolated to it."""
        k = np.array([r[0] for r in rows])
        i = int(np.clip(k.argmin(), 1, len(k) - 2))
        den = k[i - 1] - 2 * k[i] + k[i + 1]
        t = float(np.clip(0.5 * (k[i - 1] - k[i + 1]) / den, -1, 1)) if den > 0 else 0.0
        n = i + (1 if t > 0 else -1)
        c = rows[i][1] + abs(t) * (rows[n][1] - rows[i][1])
        step = self.damping[1] - self.damping[0]
        return dict(zip(LINEAR[self.axis], map(float, c)), **{DAMP[self.axis]: float(self.damping[i] + t * step)}), i


def score(ms, axis, c):
    """R2 and gain of one complete set on manoeuvres it may not have seen. For every set alike, the trim offset (the
    build's own rigging) is refitted and each manoeuvre uses its best delay."""
    ax = Axis(ms, axis, [c[DAMP[axis]]])
    v = np.array([c.get(n, 0.0) for n in LINEAR[axis]])
    v[3] = 0.0
    for _ in range(10):
        d = ax.cost(0, v).argmin(1)
        pick = np.arange(len(ms)), d
        num = (ax.xy[0][pick][:, 3] - ax.xx[0][pick][:, 3, :3] @ v[:3]).sum()
        v[3] = num / ax.xx[0][pick][:, 3, 3].sum()
    z, y = [], []
    for j, (r, own) in enumerate(ax.keep):
        nd = len(DELAYS)
        z.append(r[0][:, [d[j], nd, nd + 1, nd + 2]] @ v + r[0][:, -1])
        y.append(own)
    z, y = np.concatenate(z), np.concatenate(y)
    e = y - z
    return {"R2": round(float(1 - (e @ e) / ((y - y.mean()) @ (y - y.mean()))), 3),
            "gain": round(float(z @ y / (y @ y)), 3), "rms_dps": round(math.degrees(float(np.sqrt(np.mean(e ** 2)))), 2),
            "delay_s": round(float(DELAYS[d].mean()), 3)}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--data26", required=True)
    ap.add_argument("--data24", required=True)
    ap.add_argument("--out")
    ap.add_argument("--bootstrap", type=int, default=100)
    a = ap.parse_args()
    fit_set, valid, other = load26(a.data26, {1, 2, 3}), load26(a.data26, {4, 5, 6, 7}), load24(a.data24)
    if (len(fit_set), len(valid), len(other)) != (15, 15, 8):
        raise SystemExit("unexpected manoeuvre count: %d fit, %d validation, %d in 2023" % (len(fit_set), len(valid), len(other)))
    report, fitted, rng = {"axes": {}}, {}, np.random.default_rng(13)
    for axis in ("roll", "yaw"):
        ax = Axis(fit_set, axis)
        rows = ax.solve()
        c, i = ax.best(rows)
        fitted.update(c)
        draws = []
        for _ in range(a.bootstrap):
            w = np.bincount(rng.integers(0, len(fit_set), len(fit_set)), minlength=len(fit_set)).astype(float)
            draws.append(ax.best(ax.solve(w))[0])      # the delays are solved again in every draw
        low, high = ({n: float(np.percentile([d[n] for d in draws], q)) for n in c} for q in (5, 95))
        entry = {"fit": c, "p05": low, "p95": high, "delays_s": [float(DELAYS[d]) for d in rows[i][2]],
                 "profile": [{DAMP[axis]: float(g), "cost": r[0], LINEAR[axis][0]: float(r[1][0])}
                             for g, r in zip(ax.damping, rows)]}
        if axis == "roll":
            helix = [-d["Clda"] / d["Clp"] for d in draws]
            entry["helix_ratio"] = [-c["Clda"] / c["Clp"], float(np.percentile(helix, 5)), float(np.percentile(helix, 95))]
        report["axes"][axis] = entry
        print(axis, "mean delay %.3f s" % np.mean(entry["delays_s"]), entry.get("helix_ratio", ""))
        for n in c:
            print("  %-5s %+.4f  [%+.4f, %+.4f]" % (n, c[n], low[n], high[n]))
        print("  profile", " ".join("%.2f:%.2f/%.3f" % (g, r[0], r[1][0]) for g, r in list(zip(ax.damping, rows))[::3]))
    report["scores"] = {}
    for name, c in list(SETS.items()) + [("X8-13 fit", fitted)]:
        report["scores"][name] = {axis: {"validation_2024": score(valid, axis, c), "flight_2023": score(other, axis, c)}
                                  for axis in ("roll", "yaw")}
        for axis, row in report["scores"][name].items():
            print("%-24s %-4s 2024 %s | 2023 %s" % (name, axis, row["validation_2024"], row["flight_2023"]))
    if a.out:
        json.dump(report, open(a.out, "w"), indent=1)


if __name__ == "__main__":
    main()
