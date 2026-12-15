#include "stik_asset.hpp"
#include "stik_input.hpp"

#include <fstream>
#include <numbers>

namespace shadows::stik {
namespace {
using detail::check;
using detail::Input;
using detail::V;
using Matrix = std::array<V,4>;
constexpr unsigned knots = 65;
constexpr float pi = std::numbers::pi_v<float>;

struct Part {
    struct Primitive {
        unsigned slot, first, count;
        Box rest;
        std::vector<Box> channels;
    };
    std::vector<Primitive> primitives;
    unsigned role, hinge, linkage;
    Matrix rest;
    std::vector<Matrix> track;
    std::vector<V> positions;
    std::vector<std::vector<V>> offsets;
    bool visible(bool broken) const { return hinge != (broken ? 6u : 7u); }
};

Matrix readMatrix(Input& in) {
    return {in.point(), in.point(), in.point(), in.point()};
}

V rotate(V v, unsigned axis, float angle) {
    const float c = std::cos(angle), s = std::sin(angle);
    if (axis == 0) return {v.x, c*v.y-s*v.z, s*v.y+c*v.z};
    if (axis == 1) return {c*v.x+s*v.z, v.y, c*v.z-s*v.x};
    return {c*v.x-s*v.y, s*v.x+c*v.y, v.z};
}

// Ailerons follow their own wing's dihedral. Rotate about the authored model-space axis.
void pivot(Matrix& m, V center, V axis, float angle) {
    if (angle == 0) return;
    const float c = std::cos(angle), s = std::sin(angle);
    auto turn = [=](V v) {
        const V cross{axis.y*v.z-axis.z*v.y, axis.z*v.x-axis.x*v.z, axis.x*v.y-axis.y*v.x};
        const float dot = axis.x*v.x + axis.y*v.y + axis.z*v.z;
        return v*c + cross*s + axis*(dot*(1-c));
    };
    for (unsigned i = 0; i < 3; ++i) m[i] = turn(m[i]);
    m[3] = center + turn(m[3] + center*(-1));
}

float hingeAngle(const Pose& p, unsigned i) {
    return i == 4 ? p.propeller : p.degrees[i]*(i == 3 ? pi : -pi)/180;
}

Matrix sample(const std::vector<Matrix>& track, float u) {
    const float index = (u+1)*((knots-1)*.5f);
    const unsigned i = std::min(unsigned(index), knots-2);
    const float t = index-i;
    Matrix m;
    for (unsigned j = 0; j < 4; ++j) m[j] = track[i][j]*(1-t) + track[i+1][j]*t;
    return m;
}

struct Gear {
    float unit, leg, spring, travel, cap, share;
    V main[2], nose;
    float slide, excess, bow;

    void solve(const Pose& p) {
        const V up{p.up[0], p.up[1], p.up[2]};
        main[0] = up * p.compression[0];
        main[1] = up * p.compression[1];
        nose = rotate(up, 1, -p.steering) * p.compression[2];
        slide = std::clamp(share*nose.y, 0.f, travel);
        const float shortening = std::clamp(nose.y-slide, 0.f, pi*pi*cap*cap/(4*leg));
        excess = std::max(0.f, nose.y-slide-shortening);
        bow = 2*std::sqrt(leg*shortening)/pi;
    }

    void apply(unsigned role, const Pose& p, const std::array<V,9>& centers,
               Matrix& m, std::array<float,6>& weights) const {
        if (role <= 3) {
            pivot(m, centers[4+role], {1,0,0}, p.wheelAngle[role-1]);
            m[3] = m[3] + (role == 3 ? nose : main[role-1]);
        } else if (role == 4) {
            weights = {main[0].x/unit,main[0].y/unit,main[0].z/unit,
                       main[1].x/unit,main[1].y/unit,main[1].z/unit};
        } else if (role == 5) {
            m[3].y += slide+excess;
            weights = {nose.x/unit,(nose.y-slide-excess)/unit,nose.z/unit,bow/unit};
        } else if (role == 6) {
            m[3].y += excess;
            m[1] = m[1]*((spring-slide)/spring);
        }
        if (role == 3 || role >= 5) pivot(m, centers[8], {0,1,0}, p.steering);
    }
};
} // namespace

struct Asset::Data {
    std::vector<Part> parts;
    struct Roster {
        std::vector<std::uint32_t> indices;
        std::vector<Surface> surfaces;
        unsigned base = 0;
    };
    std::array<Roster,2> roster;
    std::array<V,9> centers;
    std::array<V,5> axes{};
    std::array<float,4> limits;
    Gear gear{};
    const bool withBounds;

    explicit Data(Input in, bool bounds) : withBounds(bounds) {
        check(in.word() == 90 && in.word() == knots, "wrong Stik installation");
        for (auto& limit : limits) limit = in.scalar(90);
        gear.unit = in.scalar();
        gear.leg = in.scalar();
        gear.spring = in.scalar();
        gear.travel = in.scalar();
        gear.cap = in.scalar();
        gear.share = in.scalar();
        for (unsigned i = 0; i < centers.size(); ++i) {
            centers[i] = in.point();
            if (i < 4) axes[i] = in.point();
        }
        axes[4] = {0,0,1};
        unsigned base = 0, surfaceCount = 0, elementCount = 0;
        for (unsigned i = 0; i < 90; ++i) {
            const auto role = in.word(), hinge = in.word(), linkage = in.word(), count = in.word();
            check(role <= 7 && hinge <= 7 && linkage <= 5 && (bool(role)+bool(hinge)+bool(linkage) <= 1)
                  && count && count <= 137-surfaceCount, "invalid Stik binding");
            surfaceCount += count;
            auto& part = parts.emplace_back();
            part.role = role;
            part.hinge = hinge;
            part.linkage = linkage;
            part.rest = readMatrix(in);
            if (linkage)
                for (unsigned k = 0; k < knots; ++k) part.track.push_back(readMatrix(in));
            for (unsigned j = 0; j < count; ++j) {
                const auto side = in.word(), n = in.word(), elements = in.word(), channels = in.word();
                check((side == 0 || side == 2) && n && n <= 251488-base && elements && elements%3 == 0 &&
                      elements <= 529422-elementCount && channels == (role == 4 ? 6u : role == 5 ? 4u : 0u),
                      "invalid Stik surface");
                elementCount += elements;
                auto* prim = bounds ? &part.primitives.emplace_back() : nullptr;
                if (prim) {
                    prim->slot = surfaceCount-count+j;
                    prim->first = unsigned(part.positions.size());
                    prim->count = n;
                }
                auto capture = [&](std::vector<V>& stream, Box* box) {
                    for (unsigned v = 0; v < n; ++v) {
                        const V p = in.point();
                        stream.push_back(p);
                        if (box) box->include({p.x,p.y,p.z});
                    }
                };
                capture(part.positions,prim ? &prim->rest : nullptr);
                std::vector<unsigned> local(elements);
                for (auto& index : local) {
                    index = in.word();
                    check(index < n, "invalid Stik index");
                }
                for (unsigned state = 0; state < 2; ++state) {
                    if (!part.visible(state)) continue;
                    auto& target = roster[state];
                    target.surfaces.push_back({std::uint32_t(target.indices.size()), elements, side == 2, std::uint16_t(surfaceCount-count+j)});
                    for (auto index : local) target.indices.push_back(target.base+index);
                    target.base += n;
                }
                part.offsets.resize(channels);
                for (auto& channel : part.offsets) capture(channel,prim ? &prim->channels.emplace_back() : nullptr);
                base += n;
            }
        }
        check(in.bytes.empty() && roster[0].surfaces.size() == 135 && roster[0].indices.size() == 529092 &&
              roster[0].base == 251158 && roster[1].surfaces.size() == 136 &&
              roster[1].indices.size() == 528006 && roster[1].base == 250072,
              "incomplete Stik asset");
    }
};

Asset::Asset(const std::filesystem::path& source, bool bounds) {
    std::ifstream file(source, std::ios::binary | std::ios::ate);
    constexpr size_t length = 5619148;
    check(file.tellg() == std::streampos(length), "invalid Stik asset size");
    Bytes bytes(length);
    check(file.seekg(0).read(reinterpret_cast<char*>(bytes.data()), length) && file.peek() == EOF,
          "cannot read Stik asset");
    check(std::equal(bytes.begin(), bytes.begin()+8, "ORCASST2") &&
          sha256(bytes) == digest,
          "unreviewed Stik asset");
    data = std::make_shared<Data>(Input{View(bytes).subspan(8)},bounds);
}

std::span<const std::uint32_t> Asset::indices(bool broken) const { return data->roster[broken].indices; }
std::span<const Surface> Asset::surfaces(bool broken) const { return data->roster[broken].surfaces; }

Vertex Asset::hingeTab(Vertex point, unsigned index, const Pose& pose) const {
    // Fracture vertices are already in the neutral aircraft model frame.
    Matrix m{};
    m[3] = {point.x,point.y,point.z};
    pivot(m,data->centers[index],data->axes[index],hingeAngle(pose,index));
    return {m[3].x,m[3].y,m[3].z,point.role};
}

void Asset::validate(const Pose& p) const {
    check(std::isfinite(p.propeller) && std::isfinite(p.steering) && p.throttle >= 0 && p.throttle <= 1,
          "invalid Stik command");
    for (float x : p.wheelAngle) check(std::isfinite(x), "invalid wheel angle");
    const auto& u = p.up;
    check(std::abs(u[0]*u[0] + u[1]*u[1] + u[2]*u[2] - 1) < 1e-5f, "invalid model up");
    for (float x : p.compression)
        check(x >= 0 && x <= (p.impact ? .358f : .12f), "invalid compression");
    for (unsigned i = 0; i < 4; ++i)
        check(std::abs(p.degrees[i]) <= data->limits[i], "surface beyond throw");
}

std::optional<PoseBounds> Asset::evaluate(const Pose& p, std::vector<Vertex>& result) const {
    validate(p);
    std::optional<PoseBounds> bounds;
    if (data->withBounds) bounds.emplace();
    std::array<float,5> controls{};
    for (unsigned i = 0; i < 4; ++i)
        controls[i] = p.degrees[i] / data->limits[i];
    controls[4] = 2*p.throttle-1;
    auto gear = data->gear;
    gear.solve(p);
    result.clear();
    result.reserve(251158);
    for (const auto& part : data->parts) {
        if (!part.visible(p.broken)) continue;
        auto m = part.linkage ? sample(part.track, controls[part.linkage-1]) : part.rest;
        std::array<float,6> weights{};
        if (part.role) gear.apply(part.role, p, data->centers, m, weights);
        if (part.hinge) {
            const auto i = std::min(part.hinge,5u)-1;
            pivot(m, data->centers[i], data->axes[i], hingeAngle(p,i));
        }
        auto transform = [&](V v) { return m[0]*v.x + m[1]*v.y + m[2]*v.z + m[3]; };
        for (const auto& prim : part.primitives) {
            auto local = prim.rest;
            for (size_t k=0; k<prim.channels.size(); ++k) local.add(prim.channels[k],weights[k]);
            auto& surface = (*bounds)[prim.slot];
            surface.first = unsigned(result.size())+prim.first;
            surface.count = prim.count;
            surface.box = local.transformed([&](Coord a) {
                const V q = transform({a[0],a[1],a[2]});
                return Coord{q.x,q.y,q.z};
            });
        }
        for (size_t j = 0; j < part.positions.size(); ++j) {
            V v = part.positions[j];
            for (size_t k = 0; k < part.offsets.size(); ++k) v = v + part.offsets[k][j]*weights[k];
            V q = transform(v);
            result.push_back({q.x, q.y, q.z, float(part.role == 7 ? 0 : part.role)});
        }
    }
    return bounds;
}
} // namespace shadows::stik
