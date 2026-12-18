"""FWU-45: steady-spin equilibria of the reduced model (spin_model.py) and the moment balance at a measured spin.

Run from the repository root:
  python3 -I research/fixed-wing-unification/fwu45/spin_balance.py [stem] [--elev DEG] [--rudder DEG] [--opts a,b]
                                                                     [--inertia-of-extra260]
Prints (1) the residual moments at the measured Extra 260 state scaled to the airplane (alpha 33 deg, Omega b/2V 0.37,
roll balanced by sideslip) for each candidate term, and (2) the model's own steady-spin equilibria: for each alpha the
spin rate that balances pitch (aerodynamic nose-down against the inertial nose-up), then the yaw residual along that
curve; a sign change of the yaw residual is an equilibrium (stable when dCn/dOmega < 0).
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import spin_model as S  # noqa: E402

E260 = dict(m=17.01, b=2.667, Ixx=1.53, Iyy=4.86, Izz=6.06)  # Ragheb & Selig 2013, table 1


def balanced(ap, a, w, de, dr, opts, V=15.0):
    """Sideslip in [-30, 30] deg that zeroes the roll residual (root nearest zero), with the residuals there."""
    f = lambda b: S.residual(ap, a, math.radians(b), w, de, dr, opts, V)
    prev_b, prev = None, None
    roots = []
    for b in range(-30, 31, 2):
        r = f(b)
        if prev is not None and (prev[0] > 0) != (r[0] > 0):
            lo, hi, flo = prev_b, b, prev[0]
            for _ in range(18):
                mid = 0.5 * (lo + hi)
                fm = f(mid)[0]
                if (fm > 0) == (flo > 0):
                    lo, flo = mid, fm
                else:
                    hi = mid
            roots.append(0.5 * (lo + hi))
        prev_b, prev = b, r
    if not roots:
        return None, f(0.0)
    b = min(roots, key=abs)
    return b, f(b)


def pitch_rate(ap, a, de, dr, opts, wmax=0.9):
    """Omega b/2V that balances pitch at alpha a (first root from the slow end), or None."""
    prev_w, prev = None, None
    for k in range(1, 46):
        w = wmax * k / 45
        b, r = balanced(ap, a, w, de, dr, opts)
        if prev is not None and (prev[1] > 0) != (r[1] > 0):
            lo, hi, flo = prev_w, w, prev[1]
            for _ in range(14):
                mid = 0.5 * (lo + hi)
                fm = balanced(ap, a, mid, de, dr, opts)[1][1]
                if (fm > 0) == (flo > 0):
                    lo, flo = mid, fm
                else:
                    hi = mid
            w = 0.5 * (lo + hi)
            return w, balanced(ap, a, w, de, dr, opts)
        prev_w, prev = w, r
    return None, None


def equilibria(ap, de, dr, opts, alphas=range(16, 76, 2)):
    rows, eq = [], []
    last = None
    for ad in alphas:
        a = math.radians(ad)
        w, res = pitch_rate(ap, a, de, dr, opts)
        if w is None:
            rows.append((ad, None))
            last = None
            continue
        b, r = res
        rows.append((ad, w, b, r))
        if last is not None and (last[3][2] > 0) != (r[2] > 0):
            t = last[3][2] / (last[3][2] - r[2])
            ae = last[0] + t * (ad - last[0])
            we = last[1] + t * (w - last[1])
            cv = last[3][3] + t * (r[3] - last[3][3])
            stable = last[3][2] > 0 > r[2]  # Cn falls through zero as alpha and Omega rise along the pitch curve
            eq.append((ae, we, cv, stable))
        last = (ad, w, b, r)
    return rows, eq


def report(ap, de, dr, opts):
    V = S.sink_speed(ap, 1.0)  # placeholder speed; coefficients are speed-free without the gyro term
    rows, eq = equilibria(ap, de, dr, opts)
    for ad, *rest in rows:
        if not rest or rest[0] is None:
            print(f"  a {ad:3d}  no pitch balance below Omega b/2V 0.9")
            continue
        w, b, r = rest
        print(f"  a {ad:3d}  Omega b/2V {w:.3f}  beta {b if b is None else round(b, 1)}  Cn {r[2]:+.4f}  "
              f"C_vert {r[3]:.3f}  q_h {r[4]['qh']:.2f} q_v {r[4]['qv']:.2f}")
    for ae, we, cv, st in eq:
        vz = S.sink_speed(ap, cv)
        om = we * 2 * vz / ap.b
        print(f"  EQUILIBRIUM a {ae:.1f} deg, Omega b/2V {we:.3f}, sink {vz:.1f} m/s, {math.degrees(om):.0f} deg/s "
              f"= {360 / math.degrees(om):.2f} s/turn, {'stable' if st else 'unstable'}")
    return eq


def main():
    args = sys.argv[1:]
    stem = args[0] if args and not args[0].startswith('--') else 'gp_extra_300s_60'
    ap = S.Airplane(stem)
    get = lambda k, d: float(args[args.index(k) + 1]) if k in args else d
    de = -math.radians(get('--elev', math.degrees(ap.throw['elevator'])))
    dr = math.radians(get('--rudder', math.degrees(ap.throw['rudder'])))
    opts = tuple(args[args.index('--opts') + 1].split(',')) if '--opts' in args else ()
    if '--inertia-of-extra260' in args:
        k = ap.m * ap.b ** 2 / (E260['m'] * E260['b'] ** 2)
        ap.I = [[E260['Ixx'] * k, 0, 0], [0, E260['Iyy'] * k, 0], [0, 0, E260['Izz'] * k]]
    print(f"{stem}: elevator {math.degrees(de):.1f} deg, rudder {math.degrees(dr):.1f} deg, opts {opts or '-'}, "
          f"I/(m b^2) {ap.I[0][0] / (ap.m * ap.b ** 2):.4f} {ap.I[1][1] / (ap.m * ap.b ** 2):.4f} {ap.I[2][2] / (ap.m * ap.b ** 2):.4f}")
    print("measured state (Extra 260 scaled): alpha 33, Omega b/2V 0.37")
    b, r = balanced(ap, math.radians(33), 0.37, de, dr, opts)
    print(f"  roll balanced at beta {b}; residual Cm {r[1]:+.4f} Cn {r[2]:+.4f}; C_vert {r[3]:.3f} -> sink "
          f"{S.sink_speed(ap, r[3]):.1f} m/s; tail alpha {r[4]['tail_alpha']:.1f}, fin angle {r[4]['fin_beta']:.1f}, "
          f"q_h {r[4]['qh']:.2f}, q_v {r[4]['qv']:.2f}")
    report(ap, de, dr, opts)


if __name__ == '__main__':
    main()
