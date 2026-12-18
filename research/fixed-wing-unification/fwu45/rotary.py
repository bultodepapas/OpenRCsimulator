"""FWU-45: rotary-balance increments of the reduced model (rotation about the velocity vector at alpha, beta 1.3 deg,
controls neutral), for comparison with FASER (Owens/Denham 2016 figs. 20, 23, 25). Run from the repository root:
  python3 -I research/fixed-wing-unification/fwu45/rotary.py [stem ...]"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import spin_model as S  # noqa: E402

for stem in sys.argv[1:] or ["jensen_ugly_stik_60", "gp_extra_300s_60"]:
    ap = S.Airplane(stem)
    V = 20.0
    qS = 0.5 * S.RHO * V * V * ap.S
    for opts in ((), ("body41",), ("body41", "wake_q", "shadow")):
        for a in (25, 34, 50):
            base, _ = S.loads(ap, math.radians(a), math.radians(1.3), 0.0, 0, 0, opts, V)
            cells = []
            for w in (0.15, 0.3, 0.5):
                F, _ = S.loads(ap, math.radians(a), math.radians(1.3), w, 0, 0, opts, V)
                cells.append(f"{w:.2f}: dCl {(F[3] - base[3]) / (qS * ap.b):+.3f} dCm {(F[4] - base[4]) / (qS * ap.c):+.3f} "
                             f"dCn {(F[5] - base[5]) / (qS * ap.b):+.4f}")
            print(stem, "+".join(opts) or "today", "alpha", a, " | ".join(cells))
