// M17. Binary64 blockage of a uniform solar cap by a long opaque strip.
// No incident cosine or material response. Offset indices are in 0.1 mm.
#include <algorithm>
#include <cmath>
#include <cstdlib>
#include <iomanip>
#include <iostream>
#include <numbers>

namespace {
constexpr double pi = std::numbers::pi;
constexpr double alpha = .265*pi/180.;
const double k = std::tan(alpha);
const double cap = 4*pi*std::pow(std::sin(alpha/2), 2);

void require(bool ok, const char* message) {
    if (!ok) {
        std::cerr << "FAIL " << message << '\n';
        std::exit(1);
    }
}

// Independent longitude integral. At longitude t the limiting latitude b
// satisfies cos(b) cos(t) = cos(alpha). The strip edges lie inside the cap
// throughout this crop. Integrate 2 sin(b) dt by composite Simpson.
double reference(int offset, int n) {
    const double center = offset*.0001;
    const double start = std::atan((center-.01)/100.);
    const double end = std::atan((center+.01)/100.);
    const double step = (end-start)/n;
    double sum = 0.;
    for (int j=0; j<=n; ++j) {
        const double t = start+j*step;
        const double sin_b = std::sqrt(std::sin(alpha+t)*std::sin(alpha-t))/std::cos(t);
        const int weight = j==0 || j==n ? 1 : (j%2 ? 4 : 2);
        sum += weight*2*sin_b;
    }
    return sum*step/(3*cap);
}

enum class Rows { parallel, perpendicular, split_parallel };

// Slope disc x^2+y^2 <= k^2. Integrate dx/(1+x^2+y^2)^(3/2) along each
// chord, then use midpoint rows in t where y=k sin(t) and dy=half dt.
double chords(int offset, Rows rows, int n) {
    const double lo = (offset-100)/1e6, hi = (offset+100)/1e6;
    // Parallel strip edges are events. The two outer bands contribute zero.
    const bool split = rows == Rows::split_parallel;
    const double start = split ? std::asin(lo/k) : -pi/2;
    const double end = split ? std::asin(hi/k) : pi/2;
    const double step = (end-start)/n;
    double sum = 0.;
    for (int j=0; j<n; ++j) {
        const double t = start+(j+.5)*step;
        const double y = k*std::sin(t), half = k*std::cos(t);
        const double s = 1+y*y;
        const auto primitive = [s](double x) { return x/(s*std::sqrt(s+x*x)); };
        double a = -half, b = half;
        if (rows == Rows::perpendicular) {
            a = std::max(a,lo);
            b = std::min(b,hi);
        } else if (y < lo || y > hi) {
            continue;
        }
        if (a < b) sum += (primitive(b)-primitive(a))*half;
    }
    return sum*step/cap;
}
} // namespace

int main() {
    using enum Rows;
    require(std::abs(reference(0,64)-.027526580330163)<1e-12 &&
            std::abs(reference(1000,64)-.026875259977916)<1e-12, "M17 reference");
    const double nearest_mm = 100000*k*std::sin(pi/128);
    require(nearest_mm>11.35 && nearest_mm<11.36 && chords(0,parallel,64)==0.,
            "parallel strip missed");
    require(std::abs(chords(0,perpendicular,64)-.0275314891981)<1e-12,
            "perpendicular strip");
    require(std::abs(chords(0,split_parallel,8)-.0275266473509)<1e-12,
            "strip edge events");

    int missed = 0;
    double along = 0., across = 0., split = 0.;
    for (int i=-1000; i<=1000; ++i) {
        const double exact = reference(i,64);
        require(std::abs(reference(i,32)-exact)<1e-12, "longitude convergence");
        const double p = chords(i,parallel,64);
        const double q = chords(i,perpendicular,64);
        const double r = chords(i,split_parallel,8);
        require(p>=0. && p<=1. && q>0. && q<=1. && r>0. && r<=1., "chord range");
        missed += p==0.;
        along = std::max(along,std::abs(p-exact));
        across = std::max(across,std::abs(q-exact));
        split = std::max(split,std::abs(r-exact));
    }
    require(missed==227 && std::abs(along-.027526580330163)<1e-12, "parallel sweep");
    require(across<1.8e-5, "perpendicular sweep");
    require(split<6.71e-8, "event sweep");
    std::cout << std::setprecision(12) << "nearest row mm " << nearest_mm
              << " parallel misses " << missed << "/2001\n"
              << "PASS max blockage error parallel64 " << along
              << " perpendicular64 " << across << " split8 " << split << '\n';
}
