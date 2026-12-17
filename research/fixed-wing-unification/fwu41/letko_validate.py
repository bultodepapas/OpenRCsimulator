"""FWU-41 (e): the body law against Letko & Williams, NACA TN 3551 (1955), fuselages alone F1-F4.
Geometry: table I (circular R(x), square/rectangular equal-area sections, corner radius R/3), table II (S 324 in^2,
b 36 in, c 9.19 in; length 45 in, volume 823 in^3), fig. 5 (unswept moment reference 23.98 in from the nose).
Measured (read from figs. 8a and 19a, per deg on S, b or c; reading accuracy about +-0.0002/deg):
Run: python3 -I letko_validate.py [eta_after] [cdc]"""
import math, sys
from body_law import Body, derivatives

IN = 0.0254
X = [0, 2, 4, 6, 8, 10, 12, 14, 16, 18, 20, 22, 24, 26, 28, 30, 32, 34, 36, 38, 40, 42, 44, 45]
R = [0, .64, 1.2, 1.68, 2.09, 2.42, 2.67, 2.85, 2.96, 3.0, 2.99, 2.97, 2.93, 2.87, 2.79, 2.70, 2.60, 2.47, 2.33, 2.18,
     2.01, 1.82, 1.61, 1.50]
S, B, C = 324*IN*IN, 36*IN, 9.19*IN
XM = 23.98*IN


def half(shape, r):
    """(half-height d, half-width w) of the equal-area section."""
    if shape == 'F1':
        return r, r
    if shape == 'F2':
        w = r*math.sqrt((math.pi+(4-math.pi)/9)/4)
        return w, w
    w = 2/3*r
    d = r*r*(math.pi+(4-math.pi)/9)/(4*w) if r > 0 else 0.0
    return (d, w) if shape == 'F3' else (w, d)


# measured, fig. 19a (per deg, wing S and b) at alpha 0, and fig. 8a/(TN text) Cm slope per deg on S c
MEAS = {'F1': dict(CYb=-0.0028, Cnb=-0.0013, Cma=0.0065), 'F2': dict(CYb=-0.0015, Cnb=-0.0014, Cma=0.0070),
        'F3': dict(CYb=-0.0037, Cnb=-0.0026, Cma=0.0045), 'F4': dict(CYb=-0.0015, Cnb=-0.0009, Cma=0.0110)}
# square body normal force per side area (record D10-R2 section 7, from fig. 8a CL, CD)
CN_SQ = {16: 0.047, 20: 0.089, 24: 0.127, 28: 0.164, 32: 0.199}
SIDE = {'F1': 206, 'F2': 186, 'F3': 250, 'F4': 136}


def body(shape, eta, cdc, pitch=True, t1=None, t2=None, eh=1.0):
    st = []
    for x, r in zip(X, R):
        d, w = half(shape, r*IN)
        st.append((x*IN, 0.0, 2*d, 2*w))
    return Body(st, (XM, 0.0, 0.0), cdc=cdc, eta_after=eta, pitch_potential=pitch, theta1=t1, theta2=t2, eta_high=eh)


def main():
    eta = float(sys.argv[1]) if len(sys.argv) > 1 else 0.2
    cdc = float(sys.argv[2]) if len(sys.argv) > 2 else 0.91
    t1 = float(sys.argv[3]) if len(sys.argv) > 3 else None
    t2 = float(sys.argv[4]) if len(sys.argv) > 4 else None
    print(f"eta_after {eta}, eta*cd_c {cdc}")
    print("body  CYb/deg meas  law   | Cnb/deg meas  law   | Cma/deg meas law (pitch potential on)")
    for k in ('F1', 'F2', 'F3', 'F4'):
        bd = body(k, eta, cdc, True, t1, t2)
        d = derivatives(bd, 30.0, 0.0, S, B, C)
        m = MEAS[k]
        # Cm about the reference: body FRD My positive nose up; CZa sign -> CL slope
        print(f"{k}   {m['CYb']:+.4f} {d['CYb']/57.2958:+.4f} | {m['Cnb']:+.4f} {d['Cnb']/57.2958:+.4f} |"
              f" {m['Cma']:+.4f} {d['Cma']/57.2958:+.4f}  side area law {bd.side_area()/IN/IN:.0f} in2 vs {SIDE[k]}")
    # CN(alpha) of the square body per side area: crossflow in the pitch plane is the planform (width) for F2 = side.
    bd = body('F2', eta, cdc, True, t1, t2)
    Sside = SIDE['F2']*IN*IN
    print("F2 CN per side area: alpha meas law (pot, visc)")
    for a, cn in [(4,None),(8,None),(12,None)]+list(CN_SQ.items()):
        pass
    for lab, kk in (('ramp', dict(t1=t1, t2=t2)), ('ramp to 0.55', dict(t1=4, t2=14, eh=0.55)), ('no ramp', {})):
      bd = body('F2', eta, cdc, True, **kk)
      print('  F2 CN', lab, ' '.join(f"{a}:{cn}/{-bd.loads((30*math.cos(math.radians(a)),0,30*math.sin(math.radians(a))),(0,0,0))[2]/(0.5*1.225*900*Sside):.3f}" for a, cn in CN_SQ.items()))
    for a, cn in []:
        V = 30.0
        ar = math.radians(a)
        tot, pot, vis = bd.loads((V*math.cos(ar), 0.0, V*math.sin(ar)), (0, 0, 0), parts=True)
        q = 0.5*1.225*V*V
        print(f"  {a:2d}  {cn if cn else 0:.3f}  {-tot[2]/(q*Sside):.3f}  ({-pot[2]/(q*Sside):.3f}, {-vis[2]/(q*Sside):.3f})")


if __name__ == '__main__':
    main()


def moments():
    """Pitching moment at large alpha about the unswept reference (fig. 8a, read +-0.01): the potential couple's
    large-angle behaviour, which the sideslip fade of today's body_cn_beta removes."""
    meas = {'F2': {4: 0.03, 8: 0.055, 12: 0.07, 16: 0.10, 20: 0.12, 24: 0.145, 28: 0.165, 32: 0.18},
            'F1': {4: 0.025, 8: 0.05, 12: 0.07, 16: 0.09, 20: 0.10, 24: 0.11, 28: 0.13, 32: 0.145}}
    for k in ('F1', 'F2'):
        for label, kw in (('ramp 4-14', dict(t1=4, t2=14)), ('ramp to 0.55', dict(t1=4, t2=14, eh=0.55)), ('no ramp', {})):
            bd = body(k, 0.15, 0.6, True, **kw)
            cells = []
            for a, cm in meas[k].items():
                ar = math.radians(a); V = 30.0; q = 0.5*1.225*V*V
                tot = bd.loads((V*math.cos(ar), 0.0, V*math.sin(ar)), (0, 0, 0))
                cells.append(f"{a}:{cm:.3f}/{tot[4]/(q*S*C):.3f}")
            print(f"{k} Cm meas/law ({label}): " + " ".join(cells))


if __name__ == '__main__' and len(sys.argv) > 1 and sys.argv[1] == 'moments':
    pass
