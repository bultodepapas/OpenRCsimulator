"""FWU-23 independent answer: the static propeller jet over the inboard wing with a tilted thrust axis.

Geometry only, from first principles: the jet is a tube of radius R about the line through the hub along the shaft
(aft), in the LE frame [x aft, y right, z up]. A wing strip at span station y (evaluated in the hinge plane
x = stations[3], at the reference-point height) is immersed by smoothstep(clamp(1.5 - d^2/R^2, 0, 1)), d being its
distance to the line, computed here with a cross product |(P - H) x e|. The jet velocity sqrt(2) w is along the shaft
and the swirl Gamma (a x rho)/max(d^2, core^2) turns about it. The section law (bounded normal coefficient, BG-05c)
and the strip moment arms are the law's own conventions; the tube geometry and the span integral are independent of
app/physics/slipstream.gd (no OpenRC code imported; composite 5-point Gauss with 4,000 panels per part).
Prints, per case, the static increment [Fx, Fy, Fz, Mx, My, Mz] about the CG and the immersed area per part.
"""
import math

G5 = [(-0.906179845938664, 0.236926885056189), (-0.538469310105683, 0.478628670499366), (0.0, 0.568888888888889),
      (0.538469310105683, 0.478628670499366), (0.906179845938664, 0.236926885056189)]
GEOMETRY = dict(R=0.15, hub=(-0.25, 0.01, 0.02), stations=(0.04, 0.10, 0.70, 0.18, 0.30, 0.20), b=1.6,
                arp=(0.08, 0.0, 0.01), cg=(0.09, 0.005, -0.01), slope=5.0, cd90=1.2, effectiveness=0.5,
                w=12.0, core=0.045, rho=1.2)
CASES = {  # down, right (deg), aileron left/right (rad), swirl Gamma (m^2/s)
    "axial": (0.0, 0.0, -0.3, 0.3, 0.0),
    "extra_angles": (0.5, 2.0, 0.0, 0.0, 0.0),
    "tilted_swirl": (-3.0, -4.0, 0.1, 0.2, 0.8),
}


def pressure(u, z, sine, cosine, slope, limit):
    speed2 = u * u + z * z
    if speed2 <= 0.0:
        return 0.0
    normal = z * cosine + u * sine
    ratio = slope / limit
    return -slope * normal * speed2 / math.sqrt(speed2 + (ratio * ratio - 1.0) * normal * normal)


def case(down, right, left_rad, right_rad, gamma, g=GEOMETRY, panels=4000):
    d, r = math.radians(down), math.radians(right)
    a = (math.cos(d) * math.cos(r), math.cos(d) * math.sin(r), math.sin(d))        # shaft, body FRD
    e = (a[0], -a[1], a[2])                                                         # aft along the shaft, LE frame
    st, R, hub = g["stations"], g["R"], g["hub"]
    axial = math.sqrt(2.0) * g["w"]
    loads = [0.0] * 6
    areas = [0.0, 0.0, 0.0]
    for side in (-1.0, 1.0):
        control = right_rad if side > 0 else left_rad
        for part, (lo, hi) in enumerate(((st[0], st[1]), (st[1], st[2]), (st[2], 0.5 * g["b"]))):
            angle = g["effectiveness"] * control if part == 1 else 0.0
            sine, cosine = math.sin(angle), math.cos(angle)
            h = (hi - lo) / panels
            for k in range(panels):
                for xi, wt in G5:
                    eta = lo + (k + 0.5) * h + 0.5 * h * xi
                    p = (st[3] - hub[0], side * eta - hub[1], g["arp"][2] - hub[2])     # P - H, LE frame
                    cross = (p[1] * e[2] - p[2] * e[1], p[2] * e[0] - p[0] * e[2], p[0] * e[1] - p[1] * e[0])
                    d2 = sum(c * c for c in cross)
                    s = sum(pi * ei for pi, ei in zip(p, e))
                    rho_le = [pi - s * ei for pi, ei in zip(p, e)]
                    rho_b = (-rho_le[0], rho_le[1], -rho_le[2])
                    t = min(max(1.5 - d2 / (R * R), 0.0), 1.0)
                    chord = st[4] + (st[5] - st[4]) * (2.0 * eta / g["b"])
                    area = 0.5 * h * wt * chord * t * t * (3.0 - 2.0 * t)
                    k_s = gamma / max(d2, g["core"] ** 2)
                    swirl = ((a[1] * rho_b[2] - a[2] * rho_b[1]) * k_s, (a[2] * rho_b[0] - a[0] * rho_b[2]) * k_s,
                             (a[0] * rho_b[1] - a[1] * rho_b[0]) * k_s)
                    washed = pressure(axial * a[0] - swirl[0], axial * a[2] - swirl[2], sine, cosine, g["slope"], g["cd90"])
                    n = 0.5 * g["rho"] * area * washed                               # free flow is zero at rest
                    f = (n * sine, 0.0, n * cosine)
                    arm = (g["cg"][0] - g["arp"][0], side * eta - g["cg"][1], g["cg"][2] - g["arp"][2])
                    m = (arm[1] * f[2] - arm[2] * f[1], arm[2] * f[0] - arm[0] * f[2], arm[0] * f[1] - arm[1] * f[0])
                    for c in range(3):
                        loads[c] += f[c]
                        loads[3 + c] += m[c]
                    areas[part] += area
    return loads, areas


if __name__ == "__main__":
    for name, args in CASES.items():
        loads, areas = case(*args)
        print(name, "loads", ["%.15e" % v for v in loads], "areas", ["%.10f" % v for v in areas])
