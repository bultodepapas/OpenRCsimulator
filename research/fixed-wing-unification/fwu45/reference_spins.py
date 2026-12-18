"""FWU-45 question 1: derived quantities of the measured Extra 260 spins (Ragheb & Selig 2013, table 6) and their
Froude scaling to a fleet airplane (equal relative density, equal force coefficients: V ~ sqrt(W/S), Omega ~ V/b).
Run from the repository root: python3 -I research/fixed-wing-unification/fwu45/reference_spins.py [stem]"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import spin_model as S  # noqa: E402

G = 9.80665
B, M, AREA, CBAR = 2.667, 17.01, 1.311822, 0.507  # table 1
NU = 1.55e-5  # E: kinematic viscosity on a warm day; the paper used day-specific METAR values
# name, phi, theta, p, r, Vz, Re, omega (paper), Rs (paper)
ROWS = [("T0R1E1A0-Lft-Up 1", 0.7, -56.6, -238.1, -158.9, 15.9, 0.65e6, -0.20, 1.93),
        ("T0R1E1A0-Lft-Up 2", 1.0, -55.8, -232.7, -157.4, 14.8, 0.58e6, -0.22, 1.91),
        ("T0R1E1A0-Lft-Up 3", 0.2, -57.4, -235.3, -150.3, 15.7, None, -0.20, 2.23),
        ("T0R1E1A0-Rght-Up", -1.3, -56.7, 239.6, 157.9, 16.8, 0.65e6, 0.16, 1.97),
        ("T0R2E2A0-Lft-Up (high rates)", -11.2, -48.1, -134.7, -119.2, 14.2, 1.01e6, -0.10, 2.52),
        ("T2R1E1A0-Lft-Up (power)", -12.3, -59.7, -264.2, -152.6, 19.6, 0.77e6, -0.16, 2.37),
        ("T0R1E1A1-Lft-Up (pro-spin ail.)", -60.6, -59.1, -355.1, -101.0, 25.4, 1.03e6, -0.08, 5.27),
        ("T0R1E1A1-Lft-Up (cross ail.)", 13.1, -46.4, -186.9, -174.5, 14.0, 0.50e6, -0.28, 1.11)]


def main():
    stem = sys.argv[1] if len(sys.argv) > 1 else 'gp_extra_300s_60'
    ap = S.Airplane(stem)
    ws, ws_ref = ap.m / ap.S, M / AREA
    kv = math.sqrt(ws / ws_ref)
    kw = kv * B / ap.b
    mu = lambda m, s, b: (m / s) / (1.225 * b)
    print(f"mu: Extra 260 {mu(M, AREA, B):.2f}, {stem} {mu(ap.m, ap.S, ap.b):.2f}; V x{kv:.3f}, Omega x{kw:.3f}")
    print("| Spin | Ω (°/s) | s/turn | atan(p/r) vs −θ | α = 90°+θ | V_Re (m/s) | Ωb/2V (V_z … V_Re) | paper Rs check "
          f"g/(r² tan(90°+θ)) | scaled to {stem}: Ω, s/turn, sink |")
    print("| --- | --- | --- | --- | --- | --- | --- | --- | --- |")
    for name, phi, th, p, r, vz, re, om, rs in ROWS:
        Om = math.hypot(p, r)
        vre = re * NU / CBAR if re else None
        hats = [math.radians(Om) * B / 2 / v for v in (vz, vre) if v]
        rs_r = G / (math.radians(r) ** 2 * math.tan(math.radians(90 + th)))
        sc = Om * kw
        print(f"| {name} | {Om:.0f} | {360 / Om:.2f} | {math.degrees(math.atan2(abs(p), abs(r))):.1f} vs {-th:.1f} | "
              f"{90 + th:.1f} | {('%.1f' % vre) if vre else '–'} | {' … '.join('%.2f' % h for h in hats)} | "
              f"{rs_r:.2f} vs {rs} | {sc:.0f}, {360 / sc:.2f}, {vz * kv:.1f} |")


if __name__ == '__main__':
    main()
