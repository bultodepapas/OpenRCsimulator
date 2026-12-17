"""FWU-41 (f): segment-count convergence. Resample each station table to N equal-length segments (linear in h, w, z)
and compare body derivatives at alpha 4 deg and the flat-spin yaw moment with the full table.
Run from the repository root: python3 <scratch>/fwu41/converge.py"""
import math, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from fleet import load, make_body
from body_law import Body, derivatives


def resample(st, n):
    x0, x1 = st[0][0], st[-1][0]
    out = []
    for k in range(n+1):
        x = x0 + (x1-x0)*k/n
        for a, b in zip(st, st[1:]):
            if a[0] <= x <= b[0] + 1e-12:
                t = 0 if b[0] == a[0] else (x-a[0])/(b[0]-a[0])
                out.append((x,) + tuple(a[j]+t*(b[j]-a[j]) for j in (1, 2, 3)))
                break
    return out


for n in ('stik_glow_61fx_2t', 'gp_extra_300s_60', 'sebart_avanti_s_a200', 'p51d_mustang_120'):
    ac = load(n)
    bd, side, A = make_body(n, ac)
    ref = derivatives(bd, 20.0, math.radians(4), ac['S'], ac['b'], ac['c'])
    line = [f"{n:24s} full({len(bd.st)-1}) CYb {ref['CYb']:+.4f} Cnb {ref['Cnb']:+.4f} Cnr {ref['Cnr']:+.4f}"]
    for N in (3, 4, 6, 8, 12):
        st = resample(bd.st, N)
        b2 = Body(st, ac['cg'], cdc=bd.cdc, eta_after=bd.eta, theta1=4, theta2=14,
                  exposed=[0.0 if 0 <= 0.5*(a[0]+b[0]) <= ac['c'] else 1.0 for a, b in zip(st, st[1:])])
        d = derivatives(b2, 20.0, math.radians(4), ac['S'], ac['b'], ac['c'])
        line.append(f"N{N}: {d['CYb']/ref['CYb']:.2f}/{d['Cnb']/ref['Cnb']:.2f}/{d['Cnr']/ref['Cnr']:.2f}")
    print(" | ".join(line))
