"""FWU-41b: steady knife-edge of the Extra 300S, Ugly Stik and P-51 under four fuselage side-force models.
Run from the repository root:  python3 research/fixed-wing-unification/fwu41/knife_edge.py

A reduced 3-DOF model in the vertical plane (wings vertical, alpha 0, no rates), not the simulator: oracle/local blend
by the sideslip weight (smoothstep 15->25 deg), fin with linear lift to 12 deg and a plate law by 24 deg, slipstream
on the fin, propeller thrust from the authored Ct(J) at a fixed rpm, propeller normal force from the authored table,
airplane CD0. Models of the body (local side): A today's terms; B FWU-41 slender-body-v1 with residuals; C the
FWU-41b law (B with Polhamus section c_d, the DATCOM K_i wing-body interference and the oracle rebuilt, no residual);
D Selig's per-segment side-lift curve (AIAA 2010-7635 fig. 14) with an assumed plate drag, local only.
Every constant marked E in the record is an estimate; this script states them in one place (CONST)."""
import math, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from fleet import load, make_body, old_law, val
from analysis import new_law
from body_law import derivatives
import json

RHO = 1.225; G0 = 9.80665
CONST = dict(fin_lin=12.0, fin_end=24.0, fin_cd90=1.2, wash_imm=0.6, eta=0.5, half_power_rpm=0.5 ** (1/3))
# Per airplane: rudder max (F controls.max_throw), wing height z_w/(d/2) (+ low, - high; C from geometry.json),
# section corner-radius ratio r/b (E, judged from the drawings) and section class.
AIR = {
    'gp_extra_300s_60': dict(zw=+0.41, rb=0.20, cls='box'),
    'jensen_ugly_stik_60': dict(zw=-1.0, rb=0.05, cls='box'),
    'p51d_mustang_120': dict(zw=+0.80, rb=0.50, cls='round'),
}
# Polhamus NASA TR R-29 fig. 9: subcritical section c_d, square face-on (r/b) and circle (r/b 0.5), L (read).
POLHAMUS = [(0.021, 2.0), (0.080, 1.55), (0.167, 1.25), (0.245, 1.10), (0.333, 0.95), (0.5, 1.20)]
# Selig AIAA 2010-7635 fig. 14 per-panel side-lift coefficient (read, +-0.03, +-2 deg).
SELIG = [(0, 0.0), (10, 0.07), (20, 0.20), (30, 0.50), (40, 0.75), (43, 0.79), (50, 0.71), (60, 0.55), (75, 0.28), (90, 0.0)]


def interp(tab, x):
    if x <= tab[0][0]:
        return tab[0][1]
    for (x0, y0), (x1, y1) in zip(tab, tab[1:]):
        if x <= x1:
            return y0 + (y1-y0)*(x-x0)/(x1-x0)
    return tab[-1][1]


def section_cd(rb):
    return interp(POLHAMUS[:5], rb) if rb < 0.45 else POLHAMUS[5][1]


def k_i(zw):
    """DATCOM fig. 5.2.1.1-7 as coded in Digital DATCOM (SUBLAT): 1 + 0.49 z (low), 1 - 0.85 z (high)."""
    z = max(-1.0, min(1.0, zw))
    return 1.0 + 0.49*z if z >= 0 else 1.0 - 0.85*z


def smooth(x):
    return 0.0 if x <= 0 else (1.0 if x >= 1 else x*x*(3-2*x))


class Plane:
    def __init__(self, name, model):
        self.name, self.model = name, model
        self.ac = ac = load(name)
        d = ac['d']
        self.raw = d
        self.m = ac['m']; self.W = self.m*G0
        self.S, self.b = ac['S'], ac['b']
        self.cg, self.arp = ac['cg'], ac['arp']
        self.fin = ac['fin']
        self.rud = math.radians(val(d['controls']['max_throw']['rudder']))
        pr = d['propulsion']['propeller']
        self.D = val(pr['diameter']); self.ct = val(pr['ct_table']); self.cnf = val(pr['normal_force'])
        self.n0 = val(d['propulsion']['engine']['max_rpm_static'])/60.0
        self.xp = -val(pr['thrust_line_offset'])[0]          # hub ahead of the CG (m), E: offset read as CG-relative
        self.cd0 = ac['coef']['CD0']
        bd, side, _ = make_body(name, ac)
        self.side = side
        a = AIR[name]
        self.ki = k_i(a['zw'])
        if model in ('C', 'D'):
            cc = CONST['eta']*section_cd(a['rb'])
            eh = 1.0 if a['cls'] == 'box' else 0.15
            self.body, _, _ = make_body(name, ac, cdc=cc, eta_high=eh)
        else:
            self.body = bd
        self.cc = self.body.cdc
        # oracle coefficients; C rebuilds CYb, Cnb from fin + its own geometric body (identity, kind D)
        c = ac['coef']
        self.CYb, self.Cnb, self.CYdr, self.Cndr = c['CYb'], c['Cnb'], c['CYdr'], c['Cndr']
        if model == 'C':
            g = self.geom_c()
            fin = self.fin
            arm = fin['position'][0]-self.arp[0]
            self.CYb = -fin['lift_slope']*fin['area']/self.S + g['CYb']
            self.Cnb = fin['lift_slope']*fin['area']/self.S*arm/self.b + g['Cnb']

    # --- body side force (local) --------------------------------------------------------------------------
    def body_c(self, vair):
        """slender-body-v1 with the section c_d, plus (K_i - 1) x the potential part at the wing-root LE."""
        F, pot, vis = self.body.loads(vair, (0, 0, 0), parts=True)
        fwb = (self.ki-1.0)*pot[1]
        ax = -(0.0-self.cg[0])                               # wing-root LE (x_aft 0) ahead of the CG
        return [0, F[1]+fwb, 0, F[3], 0, F[5]+ax*fwb]

    def geom_c(self):
        saved = self.body.cg, self.cg
        self.body.cg = self.cg = self.arp                    # derivatives about the ARP, as the loader identities
        V = 20.0; h = 1e-5; q = 0.5*RHO*V*V
        p = self.body_c((V, V*h, 0)); m = self.body_c((V, -V*h, 0))
        self.body.cg, self.cg = saved
        return dict(CYb=(p[1]-m[1])/(2*h)/(q*self.S), Cnb=(p[5]-m[5])/(2*h)/(q*self.S*self.b))

    def body_d(self, vair):
        """Selig: each segment's side lift from fig. 14 on its side area, drag 1.2 sin^2 (E), local velocity."""
        st = self.body.st; F = [0.0]*6
        for a, b in zip(st, st[1:]):
            dx = b[0]-a[0]; h = 0.5*(a[2]+b[2]); A = h*dx
            u, v, w = vair
            V = math.sqrt(u*u+v*v); bp = math.degrees(math.atan2(abs(v), u))
            cl = interp(SELIG, bp if bp <= 90 else 180-bp)*(1 if bp <= 90 else -1)
            cd = CONST['fin_cd90']*math.sin(math.radians(bp))**2
            q = 0.5*RHO*V*V
            # lift is perpendicular to V in the x-y plane, opposing v; drag along -V
            sv = 1 if v > 0 else -1
            fy = -q*A*(cl*u/V*sv + cd*abs(v)/V*sv)
            fx = -q*A*(cd*u/V) + q*A*cl*abs(v)/V*(1 if u >= 0 else -1)*0  # axial part of lift dropped (E)
            x = -(0.5*(a[0]+b[0])-self.cg[0])
            F[1] += fy; F[5] += x*fy
        return F

    def local_body(self, vair):
        if self.model == 'A':
            return old_law(self.ac, vair, (0, 0, 0))
        if self.model == 'B':
            return new_law(self.ac, self.body, vair)
        if self.model == 'C':
            return self.body_c(vair)
        return self.body_d(vair)

    # --- propulsion -----------------------------------------------------------------------------------------
    def prop(self, V, beta, power):
        n = self.n0*(1.0 if power >= 1.0 else CONST['half_power_rpm'])
        J = max(0.0, V*math.cos(beta)/(n*self.D))
        k = RHO*n*n*self.D**4
        T = k*interp(self.ct, J)
        Np = k*interp(self.cnf, J)*beta
        return T, Np

    # --- loads in body axes about the CG ---------------------------------------------------------------------
    def loads(self, V, beta, dr, power):
        q = 0.5*RHO*V*V
        u, v = V*math.cos(beta), V*math.sin(beta)
        T, Np = self.prop(V, beta, power)
        # fin, local: a fraction wash_imm of its area sits in the slipstream, whose axial velocity u + du comes from
        # momentum theory (far wake, E); the slipstream keeps the shaft direction, so it raises q and lowers the angle.
        fin = self.fin
        du = math.sqrt(max(0.0, u*u + 2.0*T/(RHO*math.pi*self.D**2/4))) - u
        fy_fin = 0.0
        for frac, uu in ((CONST['wash_imm'], u+du), (1.0-CONST['wash_imm'], u)):
            vv = math.sqrt(uu*uu+v*v); qq = 0.5*RHO*vv*vv
            x = math.atan2(v, uu) - fin['control_effectiveness']*dr
            ax_ = abs(x); lin = fin['lift_slope']*ax_
            plate = CONST['fin_cd90']*math.sin(ax_)*math.cos(ax_)
            wgt = smooth((math.degrees(ax_)-CONST['fin_lin'])/(CONST['fin_end']-CONST['fin_lin']))
            cl = math.copysign((1-wgt)*lin + wgt*plate, x)
            fy_fin += -qq*frac*fin['area']*cl
        xf = -(fin['position'][0]-self.cg[0])
        b_loc = self.local_body((u, v, 0.0))
        fy_loc = fy_fin + b_loc[1]
        n_loc = xf*fy_fin + b_loc[5]
        # oracle (about the ARP) with its fin+body CYb, Cnb, CYdr, Cndr
        fy_or = q*self.S*(self.CYb*beta + self.CYdr*dr)
        ax = -(self.arp[0]-self.cg[0])
        n_or = q*self.S*self.b*(self.Cnb*beta + self.Cndr*dr) + ax*fy_or
        w = 1.0 if self.model == 'D' else smooth((math.degrees(abs(beta))-15.0)/10.0)
        fy = (1-w)*fy_or + w*fy_loc
        n = (1-w)*n_or + w*n_loc
        # propeller: normal force at the hub (ahead), thrust on the axis through the CG
        fy += -Np
        n += self.xp*(-Np)
        fx = T - q*self.S*self.cd0
        return fx, fy, n, T

    def trim_beta(self, V, dr, power):
        """first sideslip (0.25..80 deg) where the yaw moment crosses zero with the given rudder."""
        prev = None
        for k in range(1, 321):
            b = math.radians(0.25*k)
            n = self.loads(V, b, dr, power)[2]
            if prev is not None and (prev > 0) != (n > 0):
                return b
            prev = n
        return None

    def rudder_for(self, V, beta, power):
        """rudder (rad) that zeroes the yaw moment at this sideslip, by bisection over +-60 deg; None if outside."""
        lo, hi = -math.radians(60), math.radians(60)
        nlo, nhi = self.loads(V, beta, lo, power)[2], self.loads(V, beta, hi, power)[2]
        if (nlo > 0) == (nhi > 0):
            return None
        for _ in range(40):
            mid = 0.5*(lo+hi); nm = self.loads(V, beta, mid, power)[2]
            if (nm > 0) == (nlo > 0):
                lo, nlo = mid, nm
            else:
                hi = mid
        return 0.5*(lo+hi)

    def parts(self, V, beta, dr, power):
        fx, fy, n, T = self.loads(V, beta, dr, power)
        lift = fx*math.sin(beta) - fy*math.cos(beta)
        drag = -(fx*math.cos(beta) + fy*math.sin(beta))   # net of thrust: < 0 means excess thrust
        return lift/self.W, T*math.sin(beta)/self.W, -drag/self.W

    def level(self, V, power):
        """level knife-edge at V: the sideslip where lift = weight with the yaw-trimming rudder.
        Returns beta deg, rudder deg (sign: holding), along-path excess thrust / W, or the best lift fraction."""
        best = (0.0, None)
        prev = None
        for k in range(1, 161):
            b = math.radians(0.5*k)
            dr = self.rudder_for(V, b, power)
            if dr is None:
                break
            lw, tw, ex = self.parts(V, b, dr, power)
            if lw > best[0]:
                best = (lw, math.degrees(b))
            if lw >= 1.0:
                return dict(ok=True, beta=math.degrees(b), dr=math.degrees(dr), excess=ex, thrust=tw)
        return dict(ok=False, best=best[0], at=best[1])

    def full_rudder(self, V, power):
        b = self.trim_beta(V, self.rud, power)
        if b is None:
            return None
        lw, tw, ex = self.parts(V, b, self.rud, power)
        return dict(beta=math.degrees(b), lw=lw, tw=tw, excess=ex)


SPEEDS = {'gp_extra_300s_60': (22.0, 33.0), 'jensen_ugly_stik_60': (22.0, 33.0), 'p51d_mustang_120': (30.0, 40.0)}


def main():
    print("FWU-41b knife-edge (reduced model). Constants:", CONST)
    print("Full rudder held: beta deg, lift/W (thrust share), excess thrust/W.  Level: beta, rudder needed (max), excess/W")
    for name in AIR:
        for model in 'ABCD':
            p = Plane(name, model)
            row = []
            for V in SPEEDS[name]:
                for pw in (1.0, 0.5):
                    f = p.full_rudder(V, pw)
                    lv = p.level(V, pw)
                    fr = "-" if f is None else f"b {f['beta']:4.1f} L/W {f['lw']:.2f} ({f['tw']:.2f}) ex {f['excess']:+.2f}"
                    lvs = (f"b {lv['beta']:4.1f} dr {lv['dr']:5.1f} ex {lv['excess']:+.2f}" if lv['ok']
                           else f"max L/W {lv['best']:.2f} at b {lv['at']}")
                    row.append(f"V{V:.0f} {int(pw*100)}%: FR {fr} | LV {lvs}")
            print(f"{name} {model} (Cc {p.cc:.2f} Ki {p.ki:.2f} CYb {p.CYb:+.3f} Cnb {p.Cnb:+.3f} rud max {math.degrees(p.rud):.0f})")
            for r in row:
                print("   ", r)


if __name__ == '__main__' and len(sys.argv) == 1:
    main()


def cp_travel():
    """body (law C) side force per side area and its centre of pressure ahead of the CG against sideslip, alpha 0,
    plus law C's small-angle body derivatives about the CG (alpha 0 and 8 deg) beside today's keys."""
    print("\nLaw C body alone: CY_side = Fy/(q S_side), x_cp ahead of the CG (m), 20 m/s, alpha 0")
    for name in AIR:
        p = Plane(name, 'C'); V = 20.0; q = 0.5*RHO*V*V
        cells = []
        for bb in (5, 10, 20, 30, 45, 60, 90):
            b = math.radians(bb)
            F = p.body_c((V*math.cos(b), V*math.sin(b), 0.0))
            cells.append(f"{bb}: {-F[1]/(q*p.side):.3f} @{F[5]/F[1]:+.2f}")
        d0 = derivatives(p.body, V, 0.0, p.S, p.b, p.ac['c']); d8 = derivatives(p.body, V, math.radians(8), p.S, p.b, p.ac['c'])
        print(f"  {name:20s} side {p.side:.4f} | " + " | ".join(cells))
        print(f"     geometry-only (no K_i) about CG a0: CYb {d0['CYb']:+.3f} Cnb {d0['Cnb']:+.4f} Clb {d0['Clb']:+.4f} Cnr {d0['Cnr']:+.4f}"
              f" | a8: CYb {d8['CYb']:+.3f} Cnb {d8['Cnb']:+.4f} Cnr {d8['Cnr']:+.4f} | oracle CYb_C {p.CYb:+.3f} Cnb_C {p.Cnb:+.3f}"
              f" (authored {p.ac['coef']['CYb']:+.3f} {p.ac['coef']['Cnb']:+.3f}; keys {p.ac['surf'].get('body_cy_beta', 0):+.3f}"
              f" {p.ac['surf'].get('body_cn_beta', 0):+.4f})")


if __name__ == '__main__' and len(sys.argv) > 1 and sys.argv[1] == 'cp':
    cp_travel()
