"""FWU-45 question 5: quasi-steady body-axis rate derivatives of the reduced model against alpha, beside the FASER
forced-oscillation values (Hoe, Owens, Denham 2012, figs. 14 and 20, read from the figures; those are oscillatory
derivatives, Clp + Clbetadot·sin(alpha) and Cnr − Cnbetadot·cos(alpha), at k 0.12-0.26). Run from the repository root:
  python3 -I research/fixed-wing-unification/fwu45/damping.py [stem ...]"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import spin_model as S  # noqa: E402

FASER = {0: (-0.40, -0.12), 10: (-0.41, -0.125), 15: (-0.42, -0.06), 20: (0.0, -0.13), 25: (0.08, -0.11),
         30: (0.08, -0.10), 35: (0.17, -0.08), 40: (0.0, None)}


def derivs(ap, ad, opts=(), V=20.0, hat=0.05):
    a = math.radians(ad)
    qS = 0.5 * S.RHO * V * V * ap.S
    rate = hat * 2 * V / ap.b
    out = {}
    for name, axis in (('p', 0), ('r', 2)):
        w = [0.0, 0.0, 0.0]
        w[axis] = rate
        Fp, _ = S.loads(ap, a, 0.0, 0.0, 0.0, 0.0, opts, V, w_body=w)
        w[axis] = -rate
        Fm, _ = S.loads(ap, a, 0.0, 0.0, 0.0, 0.0, opts, V, w_body=w)
        out['Cl' + name] = (Fp[3] - Fm[3]) / (qS * ap.b * 2 * hat)
        out['Cn' + name] = (Fp[5] - Fm[5]) / (qS * ap.b * 2 * hat)
    return out


def main():
    stems = sys.argv[1:] or ['jensen_ugly_stik_60', 'gp_extra_300s_60', 'moonrunner_x99']
    print("| Airplane | α (°) | Clp | Cnp | Clr | Cnr | Cnr with FWU-41 body | FASER Clp̄, Cnr̄ |")
    print("| --- | --- | --- | --- | --- | --- | --- | --- |")
    for stem in stems:
        try:
            ap = S.Airplane(stem)
        except Exception as exc:  # noqa: BLE001
            print(f"| {stem} | skipped: {exc} |")
            continue
        for ad in (0, 10, 15, 20, 25, 30, 35, 40):
            d = derivs(ap, ad)
            try:
                db = derivs(ap, ad, ('body41',))['Cnr']
                body = f"{db:+.3f}"
            except Exception:  # noqa: BLE001
                body = "–"
            f = FASER.get(ad, (None, None))
            fs = ", ".join("–" if x is None else f"{x:+.2f}" for x in f)
            print(f"| {stem} | {ad} | {d['Clp']:+.3f} | {d['Cnp']:+.3f} | {d['Clr']:+.3f} | {d['Cnr']:+.3f} | {body} | {fs} |")


if __name__ == '__main__':
    main()
