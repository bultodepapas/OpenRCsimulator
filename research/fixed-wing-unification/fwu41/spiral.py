"""FWU-41 (d): linear lateral modes of the 61FX Stik witness, oracle derivatives about the CG (body axes, the transfer
of Aero._global_loads lines 263-272), full-tank inventory mass and inertia, level trim at three speeds.
Run from the repository root:  python3 <scratch>/fwu41/spiral.py"""
import math, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from fleet import load

G0, RHO = 9.80665, 1.225
ac = load('stik_glow_61fx_2t')
C = ac['coef']; S, b = ac['S'], ac['b']; m = ac['m']
Ixx, Izz, Ixz = ac['Ixx'], ac['Izz'], ac['Ixz']
arp, cg = ac['arp'], ac['cg']
rx, rz = -(arp[0]-cg[0]), -(arp[2]-cg[2])
# W1 (FWU-39 re-reference, not shipped): authored values about the ARP from the witness record
W1 = dict(Clb=-0.0321710, Clp=-0.4478873, Clr=0.1017492, Cnp=0.1183599)


def modes(V, coef, dCnr=0.0, dCnb=0.0, dCYb=0.0):
    W = m*G0; q = 0.5*RHO*V*V
    CL = W/(q*S)
    alpha = (CL - coef['CL0'])/coef['CLa']
    CD = coef['CD0'] + coef['k_induced']*(CL - coef['CL_minD'])**2
    CYb = coef['CYb'] - CD + dCYb       # body-axis side force turns the drag with the wind
    # about the CG: roll gets -rz*CY, yaw gets +rx*CY (side force at the ARP)
    Clb = coef['Clb'] - rz*CYb/b; Cnb = coef['Cnb'] + rx*CYb/b + dCnb
    Clp = coef['Clp'] - rz*coef['CYp']/b; Clr = coef['Clr'] - rz*coef['CYr']/b
    Cnp = coef['Cnp'] + rx*coef['CYp']/b; Cnr = coef['Cnr'] + rx*coef['CYr']/b + dCnr
    u0, w0 = V*math.cos(alpha), V*math.sin(alpha)
    k = q*S
    Yv, Yp, Yr = k*CYb/V, k*b/(2*V)*coef['CYp'], k*b/(2*V)*coef['CYr']
    Lv, Lp, Lr = k*b*Clb/V, k*b*b/(2*V)*Clp, k*b*b/(2*V)*Clr
    Nv, Np, Nr = k*b*Cnb/V, k*b*b/(2*V)*Cnp, k*b*b/(2*V)*Cnr
    # x = [v, p, r, phi];  Ixx p' - Ixz r' = L ; Izz r' - Ixz p' = N
    Minv = np.linalg.inv(np.array([[Ixx, -Ixz], [-Ixz, Izz]]))
    A = np.zeros((4, 4))
    A[0] = [Yv/m, Yp/m + w0, Yr/m - u0, G0*math.cos(alpha)]
    LN = Minv @ np.array([[Lv, Lp, Lr, 0.0], [Nv, Np, Nr, 0.0]])
    A[1], A[2] = LN[0], LN[1]
    A[3] = [0.0, 1.0, math.tan(alpha), 0.0]
    ev = np.linalg.eigvals(A)
    real = sorted([e.real for e in ev if abs(e.imag) < 1e-9], key=abs)
    spiral = real[0]
    t = (math.log(2)/spiral) if spiral > 0 else -(math.log(2)/spiral)
    return dict(alpha=math.degrees(alpha), CL=CL, spiral=spiral, t=t, Clb=Clb, Cnb=Cnb, Clr=Clr, Cnr=Cnr,
                E=Clb*Cnr - Cnb*Clr)


def row(label, coef, **kw):
    cells = []
    for V in SPEEDS:
        r = modes(V, coef, **kw)
        cells.append(f"{'doubles' if r['spiral'] > 0 else 'halves'} {r['t']:6.1f} s")
    print(f"{label:44s} " + " | ".join(cells))
    return [modes(V, coef, **kw) for V in SPEEDS]


VS = 9.74
SPEEDS = (1.3*VS, 20.0, 30.4)
print(f"61FX: m {m:.3f} kg, CG {cg[0]:.4f}/{cg[2]:.4f}, Ixx {Ixx:.4f} Izz {Izz:.4f} Ixz {Ixz:+.4f} kg m2; ARP rx {rx:+.4f} rz {rz:+.4f}")
print(f"speeds {SPEEDS[0]:.2f} (1.3 Vs), {SPEEDS[1]:.1f} (start), {SPEEDS[2]:.1f} m/s (0.8 Vmax, Vmax 38 assumed)")
base = dict(C)
w1 = dict(C); w1.update(W1)
for V in SPEEDS:
    r0, r1 = modes(V, base), modes(V, w1)
    print(f"  V {V:5.2f}: alpha {r0['alpha']:.2f} CL {r0['CL']:.3f}; about CG base Clb {r0['Clb']:+.4f} Cnb {r0['Cnb']:+.4f} "
          f"Clr {r0['Clr']:+.4f} Cnr {r0['Cnr']:+.4f}; W1 Clb {r1['Clb']:+.4f} Clr {r1['Clr']:+.4f}; E base {r0['E']:+.5f} W1 {r1['E']:+.5f}")
row("shipped (Clb about CG -0.079)", base)
row("W1 (Clb about CG -0.0565)", w1)
row("W1 + body law dCnr -0.0024, dCnb -0.0065+0.0532*", w1, dCnr=-0.0024)
for d in (-0.01, -0.02, -0.03, -0.034, -0.04):
    row(f"W1 + dCnr {d:+.3f}", w1, dCnr=d)
row("W1 + Cnb 0.046 (25e identified, dCnb -0.023)", w1, dCnb=-0.0235)
row("W1 + Cnb 0.046 and Cnr -0.17", w1, dCnb=-0.0235, dCnr=-0.034)
# find Cnr needed for doubling >= 20 s at 1.3 Vs
lo, hi = 0.0, -0.2
for _ in range(60):
    mid = 0.5*(lo+hi)
    r = modes(SPEEDS[0], w1, dCnr=mid)
    ok = r['spiral'] < 0 or r['t'] >= 20.0
    if ok: hi = mid
    else: lo = mid
print(f"W1: dCnr needed for 'stable or doubling >= 20 s' at 1.3 Vs: {hi:+.4f} (total Cnr about CG {modes(SPEEDS[0], w1, dCnr=hi)['Cnr']:+.4f})")
