"""Synthetic TPD checks for three plan decisions. Python 3.10+, standard library only."""

from fractions import Fraction
from math import acosh, atan2, ceil, cos, exp, hypot, pi, radians, sqrt, tan
from probe import G, SIZES, check, split, terminal, RHO

HEIGHT = 12.0
WIND = (0.0, 2.25, 0.0)
PANELS = 8
PIXELS = 1080 * SIZES[1] / (2 * 100 * tan(radians(60) / 2))


def capture_ticks():
    """First integer endpoint crossing each fill threshold for the four-slot tape."""
    start, duration = 100 + 48 + 36, 144
    times = []
    for threshold in (10, 50, 90):
        # Compare smoothstep with the requested percentage using exact integers.
        first = next(i for i in range(duration + 1)
                     if 100 * i**2 * (3 * duration - 2 * i) >= threshold * duration**3)
        times.append(start + first)
    check(times == [213, 256, 300], "capture sheet")
    check(start + duration == 100 + 48 + 3 * 60 == 328, "open and depart")
    print("fill 10/50/90 percent at ticks", *times)


def drift():
    """Fully open, co-moving releases. Integrate to a plane, no added wind displacement."""
    distances = []
    for diameter in SIZES:
        vt = terminal(diameter)
        exact = vt / G * acosh(exp(HEIGHT * G / vt**2))
        # Use the earlier plan's split solver without changing the dated experiment.
        # Estimate the bracket analytically but require two consecutive numerical endpoints.
        def at(tick):
            return split(240, tick / 240, diameter, WIND, lambda *_: (WIND, RHO), opened=True)[0]

        check(abs(at(240)[1] - WIND[1]) < 1e-9, "equal east displacement at one second")
        start = int(240 * exact) - 2
        p = at(start)
        check(p[2] < HEIGHT, "bracket begins above the plane")
        for i in range(start, start + 5):
            end = at(i + 1)
            if end[2] >= HEIGHT:
                fraction = (HEIGHT - p[2]) / (end[2] - p[2])
                time = (i + fraction) / 240
                east = p[1] + fraction * (end[1] - p[1])
                check(abs(time - exact) < 0.003, "contact time")
                check(abs(east - WIND[1] * time) < 1e-9, "wind counted once")
                distances.append(east)
                print(f"{diameter:.2f} m  analytic {exact:.6f} s  chord {time:.6f} s  east {east:.6f} m")
                break
            p = end
        else:
            raise ValueError("missing contact")
    check(0 < distances[0] < distances[1] < distances[2], "equal-height ordering")


def isolate_first(contains_contact, budget):
    """A synthetic provider returns an exact existence test or None for unknown."""
    a, b = Fraction(0), Fraction(1)
    if budget < 1:
        return "unresolved", a, b
    present = contains_contact(a, b)
    if present is None:
        return "unresolved", a, b
    if not present:
        return "clear", a, b
    # Invariant: the earliest root is in [a, b] and the prefix before a is clear.
    for query in range(2, 14):
        if query > budget:
            return "unresolved", a, b
        m = (a + b) / 2
        left = contains_contact(a, m)
        if left is None:
            return "unresolved", a, b
        if left:
            b = m
        else:
            a = m
    return "hit", a, b


def contacts():
    """Known roots of synthetic parabolic gaps, with a centre away from the midpoint."""
    for mid, offset in [(0.5, -0.0625), (25/64, 0.0), (25/64, 1e-4), (25/64, -1e-4)]:
        def gap(s):
            return (s - mid) ** 2 + offset

        check(gap(0) > 0 and gap(1) > 0, "both endpoints clear")
        first = mid - sqrt(-offset) if offset <= 0 else None
        if first is not None:
            check(abs(gap(first)) < 1e-12, "known first root")
        # Uniform endpoint probes alone can miss even the entire negative interval.
        sampled = any(gap(j / 32) <= 0 for j in range(33))
        check(sampled == (mid == 0.5), "uniform probe counterexample")
        # Exact rational coefficients and a known convex minimum are test privileges.
        c, bias = Fraction(str(mid)), Fraction(str(offset))

        def certified(a, b):
            vertex = min(b, max(a, c))
            return (vertex - c) ** 2 + bias <= 0

        state, a, b = isolate_first(certified, 13)
        if first is None:
            check(state == "clear", "positive minimum")
        else:
            check(state == "hit" and float(a) <= first <= float(b), "first root enclosed")
            check(b - a == Fraction(1, 4096), "bounded interval width")
            status, a0, b0 = isolate_first(certified, 4)
            check(status == "unresolved" and a0 <= first <= b0, "budget exhaustion")
        check(isolate_first(lambda a, b: None, 13)[0] == "unresolved", "missing certificate")
        print(f"mid={mid:.6f} offset={offset:+.6f} m  first={first}  "
              f"32 segments detect={sampled}  certified={state}")


def primitive(t):
    """Integral of a 1,0,1,0... pattern in units of one panel, valid for negative t."""
    return t // 2 + min(t % 2, 1.0)


def phase(x, y, rotation):
    return PANELS * atan2(y, x) / (2 * pi) + rotation


def filtered(x, y, squeeze, rotation):
    # y is already deprojected onto a synthetic planar circular canopy.
    # Approximate a pixel by an angular box using the local L1 phase gradient.
    r2 = x * x + y * y
    if r2 < 1e-12:
        return 0.5
    width = PANELS * (abs(y) + abs(x) / squeeze) / (2 * pi * r2)
    if width >= 2:
        return 0.5
    t = phase(x, y, rotation)
    return (primitive(t + width / 2) - primitive(t - width / 2)) / width


def pattern(diameter_px, tilt, subsamples):
    """Interior pixels only. Compare stripe coverage and errors during a 1 px pan."""
    radius = diameter_px / 2
    squeeze = cos(radians(tilt))
    bound = ceil(radius) + 1
    offsets = [(i + 0.5) / subsamples - 0.5 for i in range(subsamples)]
    raw_abs = smooth_abs = raw_change = smooth_change = 0.0
    count = pairs = 0
    for rotation in (0.07, 0.41, 0.83):
        previous = {}
        for frame in range(9):
            current = {}
            for iy in range(-bound, bound + 1):
                for ix in range(-bound, bound + 1):
                    x, y = ix + 0.31 - frame / 8, (iy + 0.27) / squeeze
                    if hypot(abs(x) + 0.5, abs(y) + 0.5 / squeeze) > radius:
                        continue
                    reference = sum(
                        phase(x + dx, y + dy / squeeze, rotation) % 2 < 1
                        for dy in offsets for dx in offsets
                    ) / subsamples**2
                    raw = float(phase(x, y, rotation) % 2 < 1) - reference
                    smooth = filtered(x, y, squeeze, rotation) - reference
                    check(-1e-10 <= smooth + reference <= 1 + 1e-10, "coverage")
                    raw_abs += abs(raw)
                    smooth_abs += abs(smooth)
                    count += 1
                    current[ix, iy] = raw, smooth
                    if (ix, iy) in previous:
                        a, b = previous[ix, iy]
                        raw_change += abs(raw - a)
                        smooth_change += abs(smooth - b)
                        pairs += 1
            previous = current
    check(count > 0 and pairs > 0, "visible interior")
    return raw_abs / count, smooth_abs / count, raw_change / pairs, smooth_change / pairs


def compare_patterns():
    check(filtered(0, 0, 1, 0) == 0.5, "finite crown")
    for x in (-4.0, 0.0, 4.0):
        a = filtered(x, 1.0, 0.5, -0.22)
        b = filtered(x, 1.0, 0.5, PANELS - 0.22)
        check(abs(a - b) < 1e-12, "periodic seam")
    for rotation in (0.0, 0.41):
        left = filtered(-3.0, 1e-10, 1, rotation)
        right = filtered(-3.0, -1e-10, 1, rotation)
        check(abs(left - right) < 1e-8, "atan2 seam")
    print("diameter_px tilt_deg   raw_MAE filtered_MAE raw_change filtered_change")
    for diameter_px in (PIXELS, 12.0, 32.0):
        for tilt in (0, 45):
            low = pattern(diameter_px, tilt, 8)
            high = pattern(diameter_px, tilt, 16)
            check(max(abs(x - y) for x, y in zip(low, high)) < 0.01, "reference refinement")
            check(high[1] < high[0] and high[3] < high[2], "filter comparison")
            print(f"{diameter_px:8.3f} {tilt:5d}", *(f"{v:10.6f}" for v in high))


if __name__ == "__main__":
    capture_ticks()
    drift()
    contacts()
    compare_patterns()
