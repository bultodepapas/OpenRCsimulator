"""TPD-03a. Synthetic descent comparisons only. Run with Python 3.10+."""

from math import cos, cosh, dist, isfinite, log, pi, sin, sqrt, tanh

G, MASS, RHO, CD = 9.80665, 0.075, 1.225, 1.2
SIZES = (0.35, 0.55, 0.80)
DT_RATES = (240, 480, 960)
PACKED = 0.002  # Test input only, in square metres.
ZERO = (0.0, 0.0, 0.0)
DOWN = (0.0, 0.0, G)


def check(condition, case):
    if not condition:
        raise ValueError(case)


def terminal(d):
    return sqrt(8 * MASS * G / (RHO * CD * pi * d * d))


def area(d, t):
    x = min(1.0, max(0.0, (t - 0.15) / 0.60))
    return PACKED + (CD * pi * d * d / 4 - PACKED) * x * x * (3 - 2 * x)


def add(a, b, scale):
    return tuple(x + scale * y for x, y in zip(a, b))


def uniform(_t, _p):
    return ZERO, RHO


def shear(t, p):
    # Smooth synthetic field, independent of OpenRC's provider.
    n, e, down = p
    return (2.0 + 0.075 * down, sin(1.2 * t) - 0.03 * n, -1.2 * cos(e)), RHO * (1 + 0.001 * down)


def split(hz, seconds, d, initial, field, *, midpoint=True, opened=False):
    p, v = ZERO, initial
    h = 1.0 / hz
    for i in range(round(hz * seconds)):
        t = (i + 0.5) * h
        w, rho = field(t, add(p, v, h / 2))
        cda = CD * pi * d**2 / 4 if opened else area(d, t if midpoint else i * h)
        u = add(add(v, DOWN, h / 2), w, -1)
        factor = 1 / (1 + h * rho * cda * dist(ZERO, u) / (2 * MASS))
        out = add(add(w, u, factor), DOWN, h / 2)
        p = add(p, add(v, out, 1), h / 2)
        v = out
    return p, v


def reference(hz, seconds, d, initial, field):
    """Classical RK4 on the coupled position/velocity ODE, no split steps."""
    def rate(t, state):
        v = state[3:]
        wind, rho = field(t, state[:3])
        rel = add(v, wind, -1)
        drag = -0.5 * rho * area(d, t) * sqrt(sum(u * u for u in rel)) / MASS
        return v + add(DOWN, rel, drag)

    y = ZERO + initial
    h = 1.0 / hz
    for i in range(round(hz * seconds)):
        t = i * h
        a = rate(t, y)
        b = rate(t + h / 2, add(y, a, h / 2))
        c = rate(t + h / 2, add(y, b, h / 2))
        e = rate(t + h, add(y, c, h))
        y = tuple(u + h * (v + 2 * w + 2 * x + z) / 6 for u, v, w, x, z in zip(y, a, b, c, e))
    return y[:3], y[3:]


def falling():
    # Independent closed form for an already open canopy at rest relative to its air.
    for d in SIZES:
        vt = terminal(d)
        p, v = split(240, 30, d, ZERO, uniform, opened=True)
        expected = vt**2 / G * log(cosh(30 * G / vt))
        error = abs(p[2] - expected)
        check(abs(v[2] / vt - 1) <= 0.01 and error <= 0.10, "still air")
        print(f"D={d:.2f}  terminal={vt:.9f} m/s  30 s error={error*1000:.4f} mm")

    wind = (4.0, -2.0, -3.0)
    vt, t = terminal(SIZES[1]), 0.5
    p, v = split(240, t, SIZES[1], wind, lambda *_: (wind, RHO), opened=True)
    expected_p = (2.0, -1.0, -1.5 + vt**2 / G * log(cosh(G * t / vt)))
    expected_v = (4.0, -2.0, -3.0 + vt * tanh(G * t / vt))
    check(dist(p, expected_p) < 0.0001 and dist(v, expected_v) < 0.0002, "co-moving air")
    print(f"moving air, 0.5 s  expected down={expected_p[2]:.9f} m  speed={expected_v[2]:.9f} m/s")


def transient(label, initial, field):
    d = SIZES[1]
    coarse_p, coarse_v = reference(7680, 2, d, initial, field)
    fine_p, fine_v = reference(15360, 2, d, initial, field)
    check(dist(coarse_p, fine_p) < 1e-8 and dist(coarse_v, fine_v) < 1e-8, "refine RK4")
    print(label, "RK4 at 2 s, NED metres", tuple(round(x, 9) for x in fine_p))
    results = []
    for midpoint in (False, True):
        errors = []
        for hz in DT_RATES:
            p, v = split(hz, 2, d, initial, field, midpoint=midpoint)
            check(all(map(isfinite, p + v)), "finite split")
            errors.append(1000 * dist(p, fine_p))
        print("midpoint" if midpoint else "left    ", "mm", *(f"{x:.6f}" for x in errors))
        results.append(errors)
    left, mid = results
    check(mid[0] < left[0] and mid[0] < 1.0, label + " midpoint error")
    check(all(3.5 < a / b < 4.5 for a, b in zip(mid, mid[1:])), label + " refinement")


if __name__ == "__main__":
    falling()
    transient("vertical", ZERO, uniform)
    transient("shear", (14.0, -3.0, 1.0), shear)
