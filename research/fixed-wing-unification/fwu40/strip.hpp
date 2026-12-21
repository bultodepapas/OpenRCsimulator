// FWU-40, spanwise-drag-v1. Offline experiment only. Body axes are FRD.
// CL, CD, separation and the aft force shift come from the existing
// coupled section solve. Do not fit an independent polar at each station.
#pragma once

#include <algorithm>
#include <cmath>

namespace fwu40 {
struct Vec {
    double x, y, z;
};

struct Strip {
    Vec arm; // metres from CG, including sweep and height
    double area, chord, incidence;
    double control_gain, coverage; // radians of camber shift per radian, fraction
};

struct Section {
    double cl, cd, separated;
    double cm_ac = 0, aft_shift_chords = 0, cm_per_rad = 0;
};

struct Loads {
    Vec force, moment;
    double pitch_nm;
};

enum class Drag { planar, profile, total };

inline Vec local_velocity(const Strip &s, Vec v, Vec omega) {
    const auto a = s.arm;
    return {v.x + (omega.y*a.z - omega.z*a.y),
            v.y + (omega.z*a.x - omega.x*a.z),
            v.z + (omega.x*a.y - omega.y*a.x)};
}

// Geometric angle before the induced map. The clean test uses no flaps.
inline double angle(const Strip &s, Vec flow, double deflection) {
    return std::atan2(flow.z, flow.x) + s.control_gain*s.coverage*deflection + s.incidence;
}

inline Loads loads(const Strip &s, Vec flow, const Section &c, double rho, double cd0, Drag mode,
                   double deflection = 0) {
    const auto a = s.arm;
    const double vp = std::sqrt(flow.x*flow.x + flow.z*flow.z);
    if (vp == 0.0) return {};
    const double scale = -0.5*rho*vp*s.area;
    const double drag = scale*c.cd;
    const double q_area = 0.5*rho*vp*vp*s.area;
    const double lift = q_area*c.cl;
    // Fade the chosen CD along body Y to zero at full separation.
    const double cd = mode == Drag::profile ? std::min(cd0, c.cd) : c.cd;
    const double side = mode == Drag::planar ? 0.0 : scale*cd*(1.0-c.separated)*flow.y;
    const Vec f{flow.x*drag + lift*flow.z/vp, side, flow.z*drag - lift*flow.x/vp};
    const double pitch = q_area*s.chord*c.cm_ac + c.aft_shift_chords*s.chord*f.z
        + q_area*s.chord*c.cm_per_rad*s.coverage*deflection*(1.0-c.separated);
    return {f, {a.y*f.z - a.z*f.y, a.z*f.x - a.x*f.z + pitch, a.x*f.y - a.y*f.x}, pitch};
}
} // namespace fwu40
