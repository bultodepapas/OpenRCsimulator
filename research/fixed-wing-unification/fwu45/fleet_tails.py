"""FWU-45 question 4: where each airplane's tail sits relative to the separated wing wake, and the dynamic-pressure
ratio its pieces would see at alpha 15..60 deg in straight flow (no rotation, controls neutral), with the TR 648 law
extended to separated sections (spin_model.wake_deficit). Run from the repository root:
  python3 -I research/fixed-wing-unification/fwu45/fleet_tails.py"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import spin_model as S  # noqa: E402

FLEET = ['jensen_ugly_stik_60', 'stik_glow_61fx_2t', 'mega_stick', 'gp_extra_300s_60', 'extra_300_electric',
         'big_gasser_123', 'guaro3d_twin_porter', 'p51d_mustang_120', 'f4u_corsair_250', 'sebart_avanti_s_a200',
         'turbo_lumber_evolution']
ALPHAS = (15, 20, 30, 45, 60)


def main():
    print("| Airplane | tail arm l/c_r | stab height h/c_r | crossing alpha | " +
          " | ".join(f"q_h, q_fin at {a}°" for a in ALPHAS) + " |")
    print("| --- | --- | --- | --- | " + " | ".join("---" for _ in ALPHAS) + " |")
    for stem in FLEET:
        try:
            ap = S.Airplane(stem)
        except Exception as exc:  # noqa: BLE001
            print(f"| {stem} | skipped: {exc} |")
            continue
        src = (ap.root_chord / 2.0, 0.0, ap.arp[2])
        l = ap.h['pos'][0] - src[0]
        hgt = ap.h['pos'][2] - src[2]
        cells = []
        for ad in ALPHAS:
            a = math.radians(ad)
            flow = (math.cos(a), 0.0, math.sin(a))
            cl, cdp, att = ap.polar(a)
            cd = cdp + att * ap.k * cl * cl
            eps = math.atan(ap.h['per_cl'] * cl)
            qh = 1 - S.wake_deficit(src, flow, ap.root_chord, cd, ap.h['pos'], ap.cg, eps)
            pts = S.fin_points(ap)
            qv = 1 - sum(wt * S.wake_deficit(src, flow, ap.root_chord, cd, p, ap.cg, eps) for p, wt in pts) / \
                sum(wt for _, wt in pts)
            cells.append(f"{qh:.2f}, {qv:.2f}")
        cross = math.degrees(math.atan2(hgt, l))
        print(f"| {stem} | {l / ap.root_chord:.2f} | {hgt / ap.root_chord:+.2f} | {cross:.0f}° + ε | " + " | ".join(cells) + " |")


if __name__ == '__main__':
    main()
