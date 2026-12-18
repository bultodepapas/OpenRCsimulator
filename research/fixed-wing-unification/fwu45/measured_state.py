"""FWU-45: moment residuals of the reduced model at the measured Extra 260 spin, scaled, for each candidate term,
and the recovery controls' moments there. Run from the repository root:
  python3 -I research/fixed-wing-unification/fwu45/measured_state.py [stem] [alpha_deg] [omega_hat] [beta_deg]
Defaults: gp_extra_300s_60, alpha 33, Omega b/2V 0.37 (true rotation rate, see the FWU-45 record), beta -14
(the sideslip of the runtime's own steady Stik spin; the measured spins did not record beta)."""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import spin_model as S  # noqa: E402

args = sys.argv[1:]
stem = args[0] if args else 'gp_extra_300s_60'
ad = float(args[1]) if len(args) > 1 else 33.0
w = float(args[2]) if len(args) > 2 else 0.37
bd = float(args[3]) if len(args) > 3 else -14.0
ap = S.Airplane(stem)
de, dr = -ap.throw['elevator'], ap.throw['rudder']
a, b = math.radians(ad), math.radians(bd)
print(f"{stem}: alpha {ad}, Omega b/2V {w}, beta {bd}; residual = aero - inertial (Cl, Cn on qSb; Cm on qSc)")
print("| Terms | Cl | Cm | Cn | C_vert | sink m/s | q_h | q_v | dCn rudder reversal | dCm elevator -> 0.5 down |")
print("| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |")
for opts in [(), ('body41',), ('wake_q',), ('shield',), ('wake_q', 'shield'), ('shadow',), ('wake_q', 'shadow'), ('gyro',), ('rotpitch',),
             ('body41', 'wake_q', 'shadow', 'rotpitch')]:
    r = S.residual(ap, a, b, w, de, dr, opts)
    rr = S.residual(ap, a, b, w, de, -dr, opts)
    re = S.residual(ap, a, b, w, 0.5 * ap.throw['elevator'], dr, opts)
    print(f"| {'+'.join(opts) or 'today'} | {r[0]:+.4f} | {r[1]:+.4f} | {r[2]:+.4f} | {r[3]:.3f} | "
          f"{S.sink_speed(ap, r[3]):.1f} | {r[4]['qh']:.2f} | {r[4]['qv']:.2f} | {rr[2] - r[2]:+.4f} | {re[1] - r[1]:+.4f} |")
h = ap.h
cam = h['camber']
h['camber'] = 0.0
r0 = S.residual(ap, a, b, w, de, dr, ())
re0 = S.residual(ap, a, b, w, 0.5 * ap.throw['elevator'], dr, ())
h['camber'] = cam
print(f"without the FWU-33 split camber: Cm {r0[1]:+.4f}, dCm elevator -> 0.5 down {re0[1] - r0[1]:+.4f}")
