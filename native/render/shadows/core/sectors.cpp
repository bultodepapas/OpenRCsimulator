#include "sectors.hpp"

#include <algorithm>
#include <cmath>
#include <limits>
#include <stdexcept>

namespace shadows::core {
namespace {
bool valid(Bounds b) {
    auto ordered = [](double a, double z) { return std::isfinite(a) && std::isfinite(z) && a <= z; };
    return ordered(b.low.x,b.high.x) && ordered(b.low.y,b.high.y) && ordered(b.low.z,b.high.z);
}

// Minimum box projection, rounded down even under cancellation. Invalid
// intermediates disable this exclusion plane. Device error belongs in support.
double lower(Bounds b, Point n) {
    auto down = [](double x) {
        return std::nextafter(x,-std::numeric_limits<double>::infinity());
    };
    auto term = [&](double a, double z, double k) { return down((k < 0 ? z : a)*k); };
    const auto x = term(b.low.x,b.high.x,n.x);
    const auto y = term(b.low.y,b.high.y,n.y);
    const auto z = term(b.low.z,b.high.z,n.z);
    return down(down(x+y)+z);
}
} // namespace

Crop receiverCrop(const Cascades& layers, unsigned index, std::optional<double> depthMargin) {
    if (index>=layers.count || index>=layers.slices.size()) throw std::invalid_argument("invalid layer");
    const auto& slice = layers.slices[index];
    const auto& [u,v,w] = layers.light;
    constexpr double inf = std::numeric_limits<double>::infinity();
    Bounds b{{inf,inf,inf},{-inf,-inf,-inf}};
    for (auto p : slice.receivers) {
        auto extend = [&](Point n, double& lo, double& hi) {
            const auto a = lower({p,p},n), z = -lower({p,p},{-n.x,-n.y,-n.z});
            if (!std::isfinite(a) || !std::isfinite(z)) throw std::invalid_argument("invalid receiver");
            lo = std::min(lo,a);
            hi = std::max(hi,z);
        };
        extend(u,b.low.x,b.high.x);
        extend(v,b.low.y,b.high.y);
        extend(w,b.low.z,b.high.z);
    }
    return {layers.light,b,layers.support,slice.pitch,depthMargin};
}

bool submit(const Crop& crop, size_t count, const std::optional<Bounds>& world) {
    if (!count) return false;
    if (!world || !valid(*world) || !valid(crop.receivers)) return true;
    const auto& [axes,r,s,pitch,margin] = crop;
    constexpr double tolerance = 32*std::numeric_limits<double>::epsilon();
    for (auto n : {axes.u,axes.v,axes.w})
        if (!(std::abs(n.x*n.x+n.y*n.y+n.z*n.z-1.)<tolerance)) return true;
    auto perpendicular = [](Point a, Point b) { return std::abs(a.x*b.x+a.y*b.y+a.z*b.z)<tolerance; };
    if (!perpendicular(axes.u,axes.v) || !perpendicular(axes.u,axes.w) || !perpendicular(axes.v,axes.w))
        return true;
    if (!s.pixels || !(pitch>0) || !(s.extraMetres>=0 && s.reachTexels>=.5 && s.reserveTexels>=0))
        return true;
    auto up = [](double v) { return std::nextafter(v,std::numeric_limits<double>::infinity()); };
    // Even a near-orthogonal double basis can drift laterally on an
    // extremely long ray. Bound the distance by the sum of the two radii.
    auto radius = [](Bounds b) {
        return std::max(std::abs(b.low.x),std::abs(b.high.x)) +
               std::max(std::abs(b.low.y),std::abs(b.high.y)) +
               std::max(std::abs(b.low.z),std::abs(b.high.z));
    };
    const double drift = 2*tolerance*(radius(*world)+radius(r));
    const double range = up(drift+up(s.extraMetres+up(pitch*up(s.reachTexels+s.reserveTexels))));
    if (!std::isfinite(range)) return true;
    auto outside = [&](Point n, double a, double z) {
        return lower(*world,n) > up(z+range) || lower(*world,{-n.x,-n.y,-n.z}) > up(-a+range);
    };
    if (outside(axes.u,r.low.x,r.high.x) || outside(axes.v,r.low.y,r.high.y)) return false;
    return !(margin && *margin>=0 && lower(*world,axes.w)>up(r.high.z+*margin));
}
} // namespace shadows::core
