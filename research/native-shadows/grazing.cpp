// Q38. Uniform finite source and one straight edge. Binary64 reference only.
// Angles in radians. Visibility, projected energy and material sidedness differ.
#include <algorithm>
#include <cmath>
#include <cstdlib>
#include <iomanip>
#include <iostream>
#include <numbers>

namespace {
constexpr double pi = std::numbers::pi;
constexpr double deg = pi / 180.;
constexpr double alpha = .265 * deg;

void require(bool ok, const char* message) {
    if (!ok) {
        std::cerr << "FAIL " << message << '\n';
        std::exit(1);
    }
}

struct Moment { double axial, transverse; };

// Vector integral over the part of the cap where slope u > t tan(alpha).
Moment moment(double t) {
    const double s = std::sin(alpha), c = std::cos(alpha);
    if (t <= -1.) return {pi*s*s, 0.};
    if (t >= 1.) return {0., 0.};
    const double q = std::acos(t), y = s*std::sin(q);
    const double h = std::hypot(c, s*t);
    const double d = std::atan2(y, h) / h;
    return {s*s*q - s*t*d, c*(d - y)};
}

// Visible interval in normalized slope. Limit the model to near-grazing
// normals coplanar with the cut axis. beta and shade are independent.
double analytic(double lo, double hi, double beta, double shade) {
    const double k = std::tan(alpha);
    const double horizon = -std::tan(beta) / k;
    lo = std::max({lo, horizon, -std::tan(shade) / k});
    if (lo >= hi) return 0.;
    const auto a = moment(lo), b = moment(hi);
    const double s = std::sin(alpha);
    return ((a.axial-b.axial)*std::sin(shade) +
            (a.transverse-b.transverse)*std::cos(shade)) / (pi*s*s);
}

// Independent integration of the radiance in slope space. Integrate the
// v direction analytically, then composite Simpson over u=k cos(theta).
// Split every possible discontinuity before integration. Test sidedness
// by dot products inside each interval, without using the moment routine.
double integrate(double lo, double hi, double beta, double shade, int n) {
    const double k = std::tan(alpha);
    const auto angle = [&](double b) {
        return std::acos(std::clamp(-std::sin(b)/(k*std::cos(b)), -1., 1.));
    };
    const double end = std::acos(lo), start = std::acos(hi);
    double edges[] = {start, std::clamp(angle(beta), start, end),
                      std::clamp(angle(shade), start, end), end};
    std::sort(edges, edges+4);
    const auto dot = [&](double b, double a) {
        return std::sin(b) + std::cos(b)*k*std::cos(a);
    };
    double result = 0.;
    for (int i=0; i<3; ++i) {
        const double mid = .5*(edges[i]+edges[i+1]);
        if (edges[i+1] <= edges[i] || dot(beta, mid) <= 0.) continue;
        const double step = (edges[i+1]-edges[i])/n;
        double sum = 0.;
        for (int j=0; j<=n; ++j) {
            const double a = edges[i] + j*step;
            const double x = k*std::cos(a), y = k*std::sin(a), b = 1.+x*x;
            const double line = y/(b*(b+y*y)) + std::atan(y/std::sqrt(b))/(b*std::sqrt(b));
            const int w = j==0 || j==n ? 1 : (j%2 ? 4 : 2);
            sum += w * y * line * std::max(0., dot(shade,a));
        }
        result += sum*step/3.;
    }
    return result*(1.+k*k)/(pi*k*k);
}
} // namespace

int main() {
    const double tilt = 30.*deg;
    require(analytic(-1,1,-deg,tilt-deg)==0., "opaque back light");
    const double tangent = analytic(-1,1,0.,tilt);
    require(std::abs(tangent-.25084999032)<1e-10, "grazing half cap");
    require(std::abs(analytic(-1,1,deg,tilt+deg)-.51503807491)<1e-10, "whole cap");
    require(std::abs(analytic(-1,1,alpha,0.)-.000981484280908)<1e-12,
            "partial shading horizon");
    const double top = analytic(.5,1,alpha,alpha)/std::sin(alpha);
    const double bottom = analytic(-1,-.5,alpha,alpha)/std::sin(alpha);
    require(std::abs(top-.333330679695)<1e-9 && std::abs(bottom-.057668590771)<1e-9,
            "mirrored diffuse fractions");
    const double b = 2.*deg;
    const double t = 1./(1.+std::tan(alpha)/std::tan(b));
    const double m04 = analytic(-1,-t,b,b)/std::sin(b);
    require(std::abs(m04-.0206762410)<1e-9, "inclined strip orientation");
    int count = 0;
    double worst = 0.;
    for (double beta : {-deg,-alpha,-alpha/2,0.,alpha/2,alpha,deg,b,5.*deg})
        for (double offset : {-tilt,-alpha/2,0.,tilt})
            for (int i=-8; i<8; ++i)
                for (int j=i+1; j<=8; ++j) {
                    const double lo=i/8., hi=j/8., shade=beta+offset;
                    const double exact = analytic(lo,hi,beta,shade);
                    const double fine = integrate(lo,hi,beta,shade,512);
                    const double coarse = integrate(lo,hi,beta,shade,256);
                    require(std::isfinite(exact) && std::isfinite(fine) &&
                            std::abs(fine-coarse)<1e-9, "quadrature convergence");
                    const double error = std::abs(fine-exact);
                    require(error<1e-10 && exact>=-1e-10 && exact<=1.+1e-10,
                            "cap integral");
                    worst = std::max(error,worst);
                    ++count;
                }
    std::cout << std::setprecision(12) << "tangent " << tangent << " upper " << top
              << " lower " << bottom << " M04 " << m04 << '\n'
              << "PASS " << count << " intervals, max absolute error " << worst << '\n';
}
