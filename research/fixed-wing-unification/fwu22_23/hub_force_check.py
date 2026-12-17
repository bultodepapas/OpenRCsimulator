"""FWU-22 independent answer: the propeller in-plane (H) force per unit transverse speed at hover.

1. Gill and D'Andrea (2019) give K = 1/2 rho A (Omega R) k4 at zero axial flow (BG hub-sources record). Reproduce the
   Big Gasser's 0.507 N s/m (k4 0.012, D 0.7112 m, 4,660 rpm).
2. Independently, a rigid-blade element sum: two blades, uniform momentum inflow v_i = sqrt(T/(2 rho A)), a small
   transverse air speed V along x; each element's lift and profile drag act normal/along its in-plane-plus-axial
   relative velocity. H is the azimuth-averaged in-plane force along x; K = -H/V (positive = the force opposes the
   motion, i.e. damping). Two drag variants: drag on the tangential velocity only (classic C_H0 = sigma cd0 mu/4) and
   on the full in-plane velocity with the radial component (C_H0 = sigma cd0 mu/2).
No OpenRC code is imported: this is an outside check of the law's size and sign, not of its arithmetic.
"""
import math

RHO = 1.225


def gill(k4, diameter, rpm, rho=RHO):
    area = math.pi * diameter * diameter / 4.0
    return 0.5 * rho * area * (2.0 * math.pi * rpm / 60.0) * (diameter / 2.0) * k4


def bem_h(diameter, rpm, blades, chord_of, pitch_of, slope, cd0, alpha0=0.0, radial_drag=True, v=0.05, n_r=400, n_psi=720):
    R, omega = diameter / 2.0, 2.0 * math.pi * rpm / 60.0
    area = math.pi * R * R

    def forces(vt, vi):
        thrust = h = 0.0
        for i in range(n_r):
            r = R * (0.2 + 0.8 * (i + 0.5) / n_r)
            dr = 0.8 * R / n_r
            c, theta = chord_of(r / R) * R, math.atan(pitch_of / (2.0 * math.pi * r))
            for k in range(n_psi):
                psi = 2.0 * math.pi * (k + 0.5) / n_psi
                ut, ur, up = omega * r + vt * math.sin(psi), vt * math.cos(psi), vi
                inplane = math.hypot(ut, ur) if radial_drag else ut
                phi = math.atan2(up, ut)
                q = 0.5 * RHO * (ut * ut + up * up) * c * dr
                lift, drag = q * slope * (theta - alpha0 - phi), q * cd0
                drag_t = drag * (ut / inplane) * math.cos(phi) if radial_drag else drag * math.cos(phi)
                drag_r = drag * (ur / inplane) * math.cos(phi) if radial_drag else 0.0
                tang = lift * math.sin(phi) + drag_t          # along -t (opposes the blade motion)
                thrust += (lift * math.cos(phi) - drag * math.sin(phi)) * blades / n_psi
                # t = (cos psi, sin psi)... with x along the crossflow: t.x = sin psi, r.x = cos psi.
                h += -(tang * math.sin(psi) + drag_r * math.cos(psi)) * blades / n_psi
        return thrust, h

    vi = 5.0
    for _ in range(40):                                       # momentum inflow at hover
        thrust, _ = forces(0.0, vi)
        vi = 0.5 * vi + 0.5 * math.sqrt(max(thrust, 1e-9) / (2.0 * RHO * area))
    thrust, h = forces(v, vi)
    return thrust, vi, -h / v


if __name__ == "__main__":
    print("BG Gill K (k4 0.012, 4660 rpm): %.4f N s/m (record: 0.507)" % gill(0.012, 0.7112, 4660.0))
    bg_blade = [[.2, .11], [.4, .16], [.6, .15], [.8, .12], [1., .045]]
    chord = lambda x: next(a[1] + (b[1] - a[1]) * (x - a[0]) / (b[0] - a[0]) for a, b in zip(bg_blade, bg_blade[1:]) if x <= b[0] + 1e-12)
    for radial in (False, True):
        t, vi, k = bem_h(0.7112, 4660.0, 2, chord, 0.254 * 1.16, 2 * math.pi * 0.9, 0.02, radial_drag=radial)
        print("BG blade elements (%s drag): T %.1f N, v_i %.2f m/s, K %.4f N s/m" % ("radial" if radial else "tangential", t, vi, k))
    # Extra 300S: the glow installation's own propeller surrogate (app/data/glow/extra_61fx_2t.json).
    d, c, pitch, slope, cd0, a0 = 0.3048, 0.015462200390624998, 0.1524, 5.5, 0.022, -0.10223236266152576
    for rpm in (9000.0, 10000.0, 11000.0):
        for radial in (False, True):
            t, vi, k = bem_h(d, rpm, 2, lambda x: c / (d / 2.0), pitch, slope, cd0, alpha0=a0, radial_drag=radial)
            print("Extra %5.0f rpm (%s): T %.1f N, v_i %.2f, K_bem %.4f; Gill k4 0.021 %.4f, 0.012 %.4f N s/m"
                  % (rpm, "radial" if radial else "tangential", t, vi, k, gill(0.021, d, rpm), gill(0.012, d, rpm)))
