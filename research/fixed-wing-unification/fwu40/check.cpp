// Read binary64 strip receipts produced by sample.gd on little-endian hosts.
#include "strip.hpp"
#include <array>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <fstream>
#include <stdexcept>

using namespace fwu40;

static void require(bool ok, const char *what) {
    if (!ok) throw std::runtime_error(what);
}

static bool near(double a, double b) {
    return std::abs(a-b) <= 2e-12*std::max(1.0, std::abs(b));
}

static double dot(Vec a, Vec b) {
    return a.x*b.x + a.y*b.y + a.z*b.z;
}

using Receipt = std::array<double, 37>;

static void check_strip(const Receipt &v) {
    for (double x : v) require(std::isfinite(x), "nonfinite receipt");
    const Strip s{{v[0],v[1],v[2]},v[3],v[4],v[5],v[6],v[7]};
    const Vec velocity{v[8],v[9],v[10]}, rates{v[11],v[12],v[13]};
    const double control = v[14], rho = v[15], cd0 = v[16];
    const Section c{v[17],v[18],v[19],v[34],v[35],v[36]};
    require(s.area > 0 && s.chord > 0 && s.coverage >= 0 && s.coverage <= 1 &&
            c.cd >= 0 && c.separated >= 0 && c.separated <= 1 && rho > 0 && cd0 >= 0, "invalid section");
    const Vec flow = local_velocity(s, velocity, rates);
    require(near(std::remainder(angle(s, flow, control) - v[21], 2*std::acos(-1.0)), 0), "angle");
    const auto base = loads(s, flow, c, rho, cd0, Drag::planar, control);
    require(base.pitch_nm == v[20], "free pitch couple");
    const std::array<double,6> planar{base.force.x, base.force.y, base.force.z,
                                       base.moment.x, base.moment.y, base.moment.z};
    for (size_t i=0; i<planar.size(); ++i) require(planar[i] == v[22+i], "planar force/couple parity");
    size_t j = 28;
    for (Drag mode : {Drag::profile, Drag::total}) {
        const auto l = loads(s, flow, c, rho, cd0, mode, control);
        require(l.force.y == v[j] && l.moment.x == v[j+1] && l.moment.z == v[j+2], "spanwise parity");
        j += 3;
        require(l.force.x == base.force.x && l.force.z == base.force.z &&
                l.moment.y == base.moment.y, "plane or pitch changed");
        // Free couples do work separately. All power of the translational
        // force must be explained by local drag, including rotation.
        const auto &m = l.moment;
        const double power = dot(velocity,l.force) + dot(rates,m) - rates.y*l.pitch_nm;
        const double vp = std::hypot(flow.x,flow.z);
        const double expected = -0.5*rho*s.area*c.cd*vp*vp*vp + l.force.y*flow.y;
        require(l.force.y*flow.y <= 0 && near(power, expected), "power balance");
    }
}

// Geometry witnesses use controlled coefficients, not another aircraft fit.
static void geometry() {
    // Ugly Stik, inboard third of the right semispan. Compare the effective
    // angle against two independent pieces divided at the aileron root.
    constexpr double width = 0.762/3, root = 0.136515;
    const Strip inner{{0,width/2,0},width*0.3048,0.3048,-0.03,0.5,1-root/width};
    const Vec forward{20,0,0};
    const double mean = (root*(-0.03) + (width-root)*0.07)/width;
    require(near(angle(inner,forward,0.2),mean), "partial aileron");

    // F4U r59. Relative to the root, the elbow is down, the tip up.
    // Uniform 2 m/s slip, unit area, rho=1, CD=0.2 gives -4 N of side force.
    const Section clean{0,0.2,0};
    for (double down : {0.101505,-0.089031}) {
        const Strip gull{{0,0,down},1,1,0,0,0};
        const auto f = loads(gull,{20,2,0},clean,1,0.1,Drag::total);
        require(near(f.moment.x,4*down), "gull roll arm");
    }

    // Mega Stick biplane. Two equal areas centred on the gap midpoint.
    // Opposite side forces cancel but still damp roll and couple into yaw.
    constexpr double gap = 0.4099, stagger = 0.1147;
    const Vec rates{2,0,1};
    const double slip = gap + stagger/2;
    double side = 0, roll = 0, yaw = 0;
    for (double sign : {-1.0,1.0}) {
        const Strip wing{{sign*stagger/2,0,-sign*gap/2},0.5,1,0,0,0};
        const Vec flow = local_velocity(wing,forward,rates);
        const auto f = loads(wing,flow,clean,1,0.1,Drag::total);
        side += f.force.y;
        roll += f.moment.x;
        yaw += f.moment.z;
    }
    require(side == 0 && near(roll,-gap*slip) && near(yaw,-stagger*slip), "biplane couple");
    require(near(2*roll+yaw,-2*slip*slip), "biplane power");

    // A unit flat wing at constant speed has CY = -CD cos(beta) sin(beta).
    const Strip flat{{0,0,0},1,1,0,0,0};
    const double h = 0.25*std::acos(-1.0)/180;
    const Vec flow{20*std::cos(h),20*std::sin(h),0};
    const double expected = -200*std::cos(h)*std::sin(h);
    for (Drag mode : {Drag::profile,Drag::total}) {
        const double cd = mode == Drag::profile ? 0.1 : 0.2;
        require(near(loads(flat,flow,clean,1,0.1,mode).force.y,cd*expected), "flat wing");
        require(loads(flat,flow,{0,0.2,1},1,0.1,mode).force.y == 0, "separated plate");
    }
}

// Constrained translation. An external support holds forward speed and
// cancels all other forces. Exact lateral velocity decays as exp(-k*t/m).
static void refinement() {
    const Strip s{{0,0,0},1,1,0,0,0};
    const Section c{0,0.5,0};
    constexpr double mass = 0.5, initial = 3.0, duration = 0.1;
    const double exact = initial*std::exp(-20*duration);
    double previous = 1;
    for (int hz : {240,480,960}) {
        const double dt = 1.0/hz;
        double v = initial, impulse = 0, work = 0;
        for (int i=0; i<hz/10; ++i) {
            auto force = [&](double speed) {
                return loads(s,{40,speed,0},c,1.0,0.5,Drag::total).force.y;
            };
            const double a = force(v), v2 = v + 0.5*dt*a/mass;
            const double b = force(v2), v3 = v + 0.5*dt*b/mass;
            const double d = force(v3), v4 = v + dt*d/mass;
            const double e = force(v4);
            const double step = dt*(a+2*b+2*d+e)/6;
            work += dt*(a*v + 2*b*v2 + 2*d*v3 + e*v4)/6;
            impulse += step;
            v += step/mass;
        }
        const double error = std::abs(v-exact);
        const double budget = std::abs(0.5*mass*(v*v-initial*initial)-work);
        std::printf("%d Hz velocity error %.9g m/s, work residual %.9g J\n",hz,error,budget);
        require(error < 4e-7 && error*15 < previous && budget < 3e-6, "decay refinement");
        require(std::abs(impulse-mass*(exact-initial)) < 2e-7, "analytic impulse");
        require(std::abs(work-0.5*mass*(exact*exact-initial*initial)) < 3e-6, "analytic work");
        require(near(impulse, mass*(v-initial)), "momentum budget");
        previous = error;
    }
}

int main(int argc, char **argv) {
    static_assert(sizeof(double)==8);
    std::uint32_t count = 0;
    try {
        require(argc == 2, "usage: check strips.bin");
        geometry();
        refinement();
        std::ifstream input(argv[1], std::ios::binary);
        std::uint32_t magic = 0, expected = 0;
        input.read(reinterpret_cast<char*>(&magic),4);
        input.read(reinterpret_cast<char*>(&expected),4);
        require(input && magic==0x46575540 && expected>0, "receipt header");
        for (; count<expected; ++count) {
            Receipt sample{};
            input.read(reinterpret_cast<char*>(sample.data()), sizeof(sample));
            require(bool(input), "short receipt");
            check_strip(sample);
        }
        require(input.peek()==EOF && input.eof(), "trailing receipt");
        std::printf("FWU-40 %u strips matched\n",count);
    } catch (const std::exception &error) {
        std::fprintf(stderr,"FWU-40 strip %u: %s\n",count,error.what());
        return EXIT_FAILURE;
    }
}
