"""FWU-41 prototype: station-integrated slender-body + viscous crossflow fuselage law (scratch, stdlib only).

Frames: stations in the LE frame [x_aft, y_right, z_up]; loads in body FRD about the live CG, as Aero._local_loads.
v_air = the airplane's velocity through the air in body axes (u, v, w); omega = (p, q, r).

Per segment i between stations k (nose side) and k+1, local velocity at its centre V_i = v_air + omega x r_i:
  potential (Munk/slender body, Jorgensen fade):
    F_y += -rho * u_i * e_i * (Ay[k+1] - Ay[k]) * v_i * g_i       Ay = kappa*pi/4*h^2  (h = height, lateral)
    F_z += -rho * u_i * e_i * (Az[k+1] - Az[k]) * w_i * g_i * pitch_on   Az = kappa*pi/4*wd^2 (wd = width)
    e_i = 1 if the section grows in the flow direction (sign(u)*(A[k+1]-A[k]) >= 0) else eta_after
    g_i = sqrt((1 + |u_i|/|V_i|)/2) = cos(theta_i/2)   (1 at zero speed; the term is then zero anyway)
  plus the rotation term of d(A v)/dxi: A * dv/dxi, carried by evaluating v at each station (exact difference form).
  viscous crossflow (Allen-Perkins, both planes, local velocity):
    F_y += -1/2 rho * cdc * h_i * dx_i * c_i * v_i ;  F_z += -1/2 rho * cdc * wd_i * dx_i * c_i * w_i * exposed_i
    c_i = sqrt(v_i^2 + w_i^2)
Moments = r_i x F_i.  No division by speed except inside g (guarded), no atan2.
"""
import math

RHO = 1.225


def cross(a, b):
    return (a[1]*b[2]-a[2]*b[1], a[2]*b[0]-a[0]*b[2], a[0]*b[1]-a[1]*b[0])


def arm(le, cg):
    return (-(le[0]-cg[0]), le[1]-cg[1], -(le[2]-cg[2]))


class Body:
    """stations: list of (x_aft, z_centre_up, height, width) in the LE frame, nose first."""

    def __init__(self, stations, cg, cdc=0.91, eta_after=0.2, kappa=1.0, pitch_potential=False,
                 exposed=None, lateral_potential=True, theta1=None, theta2=None, eta_high=1.0):
        self.st = stations
        self.cg = cg
        self.cdc = cdc
        self.eta = eta_after
        self.kappa = kappa
        self.eta_high = eta_high
        # afterbody recovery ramps from eta_after (attached, viscous afterbody) to 1 (Jorgensen) between sin(theta1..2)
        self.s1 = math.sin(math.radians(theta1)) if theta1 is not None else None
        self.s2 = math.sin(math.radians(theta2)) if theta2 is not None else None
        self.pitch_pot = pitch_potential
        self.lat_pot = lateral_potential
        n = len(stations) - 1
        self.exposed = exposed if exposed is not None else [1.0]*n
        self.Ay = [kappa*math.pi/4*s[2]**2 for s in stations]
        self.Az = [kappa*math.pi/4*s[3]**2 for s in stations]

    def side_area(self):
        return sum(0.5*(a[2]+b[2])*(b[0]-a[0]) for a, b in zip(self.st, self.st[1:]))

    def loads(self, v_air, omega, rho=RHO, parts=False):
        F = [0.0, 0.0, 0.0]
        M = [0.0, 0.0, 0.0]
        pot = [0.0]*6
        vis = [0.0]*6
        # velocities at stations (for the potential difference) and at segment centres (viscous)
        sv = []
        for s in self.st:
            r = arm((s[0], 0.0, s[1]), self.cg)
            vel = tuple(v_air[j] + cross(omega, r)[j] for j in range(3))
            sv.append(vel)
        for i, (a, b) in enumerate(zip(self.st, self.st[1:])):
            dx = b[0]-a[0]
            mid = (0.5*(a[0]+b[0]), 0.0, 0.5*(a[1]+b[1]))
            r = arm(mid, self.cg)
            vel = tuple(v_air[j] + cross(omega, r)[j] for j in range(3))
            u, v, w = vel
            spd = math.sqrt(u*u+v*v+w*w)
            g = math.sqrt(0.5*(1.0+abs(u)/spd)) if spd > 0.0 else 1.0
            fy = fz = 0.0
            eta = self.eta
            if self.s1 is not None and spd > 0.0:
                x = (math.sqrt(v*v+w*w)/spd - self.s1)/(self.s2-self.s1)
                x = 0.0 if x <= 0.0 else (1.0 if x >= 1.0 else x*x*(3-2*x))
                eta = self.eta + (self.eta_high-self.eta)*x
            if self.lat_pot:
                dA = self.Ay[i+1]-self.Ay[i]
                e = 1.0 if (u >= 0.0) == (dA >= 0.0) else eta
                fy += -rho*u*e*(self.Ay[i+1]*sv[i+1][1]-self.Ay[i]*sv[i][1])*g
            if self.pitch_pot:
                dA = self.Az[i+1]-self.Az[i]
                e = 1.0 if (u >= 0.0) == (dA >= 0.0) else eta
                fz += -rho*u*e*(self.Az[i+1]*sv[i+1][2]-self.Az[i]*sv[i][2])*g
            fpy, fpz = fy, fz
            c = math.sqrt(v*v+w*w)
            h = 0.5*(a[2]+b[2])
            wd = 0.5*(a[3]+b[3])
            fy += -0.5*rho*self.cdc*h*dx*c*v
            fz += -0.5*rho*self.cdc*wd*dx*c*w*self.exposed[i]
            f = (0.0, fy, fz)
            m = cross(r, f)
            for j in range(3):
                F[j] += f[j]
                M[j] += m[j]
            if parts:
                fp = (0.0, fpy, fpz)
                mp = cross(r, fp)
                for j in range(3):
                    pot[j] += fp[j]; pot[3+j] += mp[j]
                    vis[j] += f[j]-fp[j]; vis[3+j] += m[j]-mp[j]
        if parts:
            return F + M, pot, vis
        return F + M


def derivatives(body, V, alpha, S, b, c, rho=RHO, h=1e-5):
    """Small-angle body derivatives about the CG at (V, alpha, beta=0): CYb, Cnb, Clb, CYr, Cnr, Clr, Cnp, Clp,
    CLa, Cma, Cmq (body axes; force/qS, moments/qSb or qSc; rates hat = rate*L/2V)."""
    q = 0.5*rho*V*V
    u0, w0 = V*math.cos(alpha), V*math.sin(alpha)

    def L(vair, om):
        return body.loads(vair, om, rho)
    base = L((u0, 0.0, w0), (0, 0, 0))
    out = {}
    dv = V*h
    lp, lm = L((u0, dv, w0), (0, 0, 0)), L((u0, -dv, w0), (0, 0, 0))
    out['CYb'] = (lp[1]-lm[1])/(2*h)/(q*S)
    out['Clb'] = (lp[3]-lm[3])/(2*h)/(q*S*b)
    out['Cnb'] = (lp[5]-lm[5])/(2*h)/(q*S*b)
    for name, idx, Lref in (('r', 2, b), ('p', 0, b)):
        d = h*2*V/Lref
        om = [0, 0, 0]; om[idx] = d; lp = L((u0, 0, w0), tuple(om)); om[idx] = -d; lm = L((u0, 0, w0), tuple(om))
        out['CY'+name] = (lp[1]-lm[1])/(2*h)/(q*S)
        out['Cl'+name] = (lp[3]-lm[3])/(2*h)/(q*S*b)
        out['Cn'+name] = (lp[5]-lm[5])/(2*h)/(q*S*b)
    # alpha: rotate velocity
    ap, am = alpha+h, alpha-h
    lp = L((V*math.cos(ap), 0, V*math.sin(ap)), (0, 0, 0)); lm = L((V*math.cos(am), 0, V*math.sin(am)), (0, 0, 0))
    out['CZa'] = (lp[2]-lm[2])/(2*h)/(q*S)
    out['Cma'] = (lp[4]-lm[4])/(2*h)/(q*S*c)
    d = h*2*V/c
    lp = L((u0, 0, w0), (0, d, 0)); lm = L((u0, 0, w0), (0, -d, 0))
    out['Cmq'] = (lp[4]-lm[4])/(2*h)/(q*S*c)
    out['CZq'] = (lp[2]-lm[2])/(2*h)/(q*S)
    return out
