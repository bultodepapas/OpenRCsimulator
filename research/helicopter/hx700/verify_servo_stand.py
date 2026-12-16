"""HELI-13a independent held-ODE integration for the synthetic HX stand."""
import argparse
import hashlib
import json
import math
from pathlib import Path

HX = Path(__file__).resolve().parents[3] / "app/data/aircraft/hx700_electric_3d_experimental.json"
# The two mixed steps request ±0.9 collective and ±(0.6, 0.3) cyclic.
# Front travel clips at ±1. Tail pitch is in radians.
TARGETS = (
    (0.5, 0.5, 0.5, 0.09),
    (1.0, 0.8598076211353316, 0.3401923788646684, -0.01),
    (-1.0, -0.8598076211353316, -0.3401923788646684, 0.19),
    (0.0, 0.0, 0.0, 0.09),
)
LAGS = (0.02, 0.02, 0.02, 0.01)


def require(condition, message):
    if not condition:
        raise ValueError(message)


def step(x, target, speed, tau, h):
    def derivative(y):
        return max(-speed, min(speed, (target - y) / tau))

    a = derivative(x)
    b = derivative(x + a * h / 2)
    c = derivative(x + b * h / 2)
    d = derivative(x + c * h)
    return x + h / 6 * (a + 2 * b + 2 * c + d)


def compare(rows, rates, subdivisions):
    actual = list(TARGETS[-1])
    error = 0.0
    for k, row in enumerate(rows):
        for i, target in enumerate(TARGETS[k // 60]):
            for _ in range(subdivisions):
                actual[i] = step(actual[i], target, rates[i], LAGS[i], 1 / (240 * subdivisions))
            error = max(error, abs(actual[i] - row["actual"][i]))
    return error


def verify(report):
    require(report["format"] == "openrc-hx700-servo-stand v1" and report["hz"] == 240
            and report["law"] == "openrc-heli-held-slew-lag-v1"
            and report["aircraft_sha256"] == hashlib.sha256(HX.read_bytes()).hexdigest(),
            "wrong stand, clock, law or aircraft")
    matched, slow, jam = report["runs"]
    peaks = []
    for run, rate in zip((matched, slow, jam), (8, 4, 0)):
        rows = run["samples"]
        rates = [8, 8, rate, 3]
        require(len(rows) == 240 and run["rates"] == rates and run["lag_s"] == list(LAGS),
                "wrong fixture or incomplete trace")
        for k, row in enumerate(rows):
            require(row["tick"] == k + 1 and row["command"] == k // 60
                    and len(row["actual"]) == 4 and all(map(math.isfinite, row["actual"]))
                    and math.isfinite(row["main_thrust_n"]) and math.isfinite(row["tail_thrust_n"]),
                    f"invalid sample {k + 1}")
        peaks.append(max(math.hypot(r["forward_rad"], r["right_rad"]) for r in rows[:60]))
        require(math.isclose(peaks[-1], run["peak_leak_rad"], abs_tol=1e-15), "incorrect cyclic peak")
        errors = [compare(rows, rates, n) for n in (4, 16, 64)]
        print(f"rear-left {rate}/s, peak cyclic {peaks[-1]:.8g} rad, max errors at 960/3840/15360 Hz", errors)
        require(errors[0] > errors[1] > errors[2] and errors[2] < 1e-6, "servo response did not converge")
    require(peaks[0] < 1e-14 < peaks[1] < peaks[2], "unexpected differential cyclic")
    thrust = [run["samples"][11]["main_thrust_n"] for run in (matched, slow, jam)]
    require(thrust[0] > thrust[1] > thrust[2], "expected less thrust with slower swash rise at 50 ms")
    for a, b, c in zip(matched["samples"], slow["samples"], jam["samples"]):
        require(c["actual"][2] == 0 and a["tail_thrust_n"] == b["tail_thrust_n"] == c["tail_thrust_n"],
                "jam moved or swash speed affected the independent fixed-inflow tail")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("report", type=Path)
    verify(json.loads(parser.parse_args().report.read_text(encoding="utf-8")))
