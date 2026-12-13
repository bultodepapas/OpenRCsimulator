// Q41/Q42. Synthetic hard-shadow sampling on a horizontal receiver.
// Dimensions are TOTAL spans. No assertion about a real aircraft fitting.
#include <algorithm>
#include <bitset>
#include <cmath>
#include <cstdlib>
#include <iomanip>
#include <iostream>
#include <numbers>

namespace {
constexpr double rad = std::numbers::pi / 180.;
constexpr int phases = 64;
struct Map { int nx, ny; double bx, by; };
struct Pitch { double cross, along; };
struct Patch { double width, length, angle; }; // angle of width axis from cross, degrees

void require(bool ok, const char* reason) {
    if (!ok) {
        std::cerr << "FAIL " << reason << '\n';
        std::exit(1);
    }
}

Pitch ground(Map m, double elevation) {
    return {m.bx / m.nx, m.by / (m.ny * std::sin(elevation * rad))};
}

using Phases = std::bitset<4096>;
// Mark phases with no lattice centre inside a rotated finite rectangle.
// Work in ground metres. Test all possibly intersecting rows and columns.
Phases missed(Pitch p, Patch shape) {
    const double c = std::cos(shape.angle * rad), s = std::sin(shape.angle * rad);
    const double radius = .5 * std::hypot(shape.width, shape.length);
    const int nx = int(std::ceil(radius / p.cross)) + 1;
    const int ny = int(std::ceil(radius / p.along)) + 1;
    Phases empty;
    int checked = 0;
    for (int i = 0; i < phases; ++i) {
        for (int j = 0; j < phases; ++j) {
            ++checked;
            bool hit = false;
            for (int ix = -nx; ix <= nx && !hit; ++ix) {
                const double x = p.cross * (ix + double(i) / phases);
                for (int iy = -ny; iy <= ny; ++iy) {
                    const double y = p.along * (iy + double(j) / phases);
                    if (2*std::abs(c*x + s*y) <= shape.width &&
                        2*std::abs(c*y - s*x) <= shape.length) {
                        hit = true;
                        break;
                    }
                }
            }
            empty.set(i*phases + j, !hit);
        }
    }
    require(checked == 4096, "phase count");
    return empty;
}

// Independent enumeration for the 45 degree fixture. Scatter every sample
// on a finer lattice back to its phase using its residue modulo 64.
Phases diagonalMisses(Pitch p) {
    Phases marked;
    const int nx = int(std::ceil(.1*64/p.cross)), ny = int(std::ceil(.1*64/p.along));
    for (int i = -nx; i <= nx; ++i) {
        for (int j = -ny; j <= ny; ++j) {
            const double x = i*p.cross/64, y = j*p.along/64;
            if ((x+y)*(x+y) <= .005*.005/2 && (y-x)*(y-x) <= .180*.180/2)
                marked.set(((i%64+64)%64)*64 + (j%64+64)%64);
        }
    }
    return ~marked;
}

double drift(double h, double elevation, double delta, double turn) {
    // Distance between footprint endpoints. Half-angle form handles small turns.
    const double a = h / std::tan(rad * elevation);
    const double b = h / std::tan(rad * (elevation + delta));
    return std::hypot(a-b, 2*std::sqrt(a*b)*std::sin(.5*rad*turn));
}

void compare(Map square, Map rectangle, double angle) {
    require(square.nx*square.ny == rectangle.nx*rectangle.ny, "equal texel budgets");
    const auto base = ground(square, angle);
    for (const auto m : {square, rectangle}) {
        const Pitch p = ground(m, angle);
        require(std::abs(p.cross*p.along - base.cross*base.along) < 1e-15, "cell area");
        const auto ribbon = missed(p, {.120, .020, 0}).count();
        const auto wire = missed(p, {.005, .180, 0}).count();
        const auto diagonal = missed(p, {.005, .180, 45});
        const double ideal = std::max(0., 1. - .020*m.ny*std::sin(rad*angle)/m.by);
        // The other dimension spans at least one pitch for these cases.
        require(.120 >= p.cross && .180 >= p.along, "axial fixture too short");
        require(std::abs(ribbon/4096. - ideal) <= 1./64, "ribbon projection");
        require(std::abs(wire/4096. - std::max(0., 1. - .005*m.nx/m.bx)) <= 1./64,
                "transverse projection");
        require(diagonal == diagonalMisses(p), "diagonal projection");
        std::cout << angle << " deg " << m.nx << 'x' << m.ny
                  << " mm=" << 1000*p.cross << ',' << 1000*p.along
                  << " miss/4096=" << ribbon << ',' << wire << ',' << diagonal.count()
                  << " continuous=" << ideal << '\n';
    }
}
}

int main() {
    constexpr Map medium{512,512,3.,3.}, tall{256,1024,3.,3.};
    const auto p = ground(medium,5.), q = ground(tall,5.);
    require(std::abs(p.along - .06722878855) < 1e-7 && p.cross == 3./512, "ground pitch");
    require(q.along*2 == p.along && q.cross == 2*p.cross, "axis exchange");
    std::cout << std::fixed << std::setprecision(6);
    compare({256,256,3.,3.}, {128,512,3.,3.}, 5.);
    for (double angle : {2., 5., 30.}) compare(medium,tall,angle);
    for (double elevation : {5., 45.}) {
        const double x = 20./std::tan(rad * elevation);
        const double y = 20./std::tan(rad * (elevation + .25));
        require(std::abs(drift(20.,elevation,.25,30.) -
                         std::hypot(x - y*std::sqrt(.75), .5*y)) < 1e-11, "compound motion");
        const double up = drift(20.,elevation,.01,0.);
        const double turn = drift(20.,elevation,0.,.01);
        std::cout << "20m " << elevation << " deg drift_mm=" << 1000*up
                  << " azimuth_mm=" << 1000*turn << '\n';
        require(std::abs(up - (elevation == 5. ? .45862 : .00698)) < 5e-6,
                "elevation invalidation");
        require(std::abs(turn - (elevation == 5. ? .0399 : .00349)) < 5e-6,
                "azimuth invalidation");
    }
    std::cout << "PASS finite footprints and moving source\n";
}
