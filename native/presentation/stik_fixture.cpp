#include "stik_fixture.hpp"
#include "tape_io.hpp"

#include <algorithm>
#include <array>
#include <bit>
#include <cmath>
#include <fstream>
#include <limits>
#include <stdexcept>
#include <utility>

namespace shadows::stik {
namespace {
void check(bool ok, const char* message) {
    if (!ok) throw std::runtime_error(message);
}

struct V {
    float x, y, z;
    V operator+(V b) const { return {x+b.x, y+b.y, z+b.z}; }
    V operator*(float k) const { return {x*k, y*k, z*k}; }
    float norm() const { return std::max({std::abs(x), std::abs(y), std::abs(z)}); }
};

struct Input {
    View bytes;
    std::uint32_t word() {
        check(bytes.size() >= 4, "truncated Stik data");
        std::uint32_t n = 0;
        for (int i = 0; i < 4; ++i) n |= std::uint32_t(bytes[i]) << (8*i);
        bytes = bytes.subspan(4);
        return n;
    }
    double real() {
        static_assert(std::numeric_limits<double>::is_iec559);
        const std::uint64_t low = word();
        const auto value = std::bit_cast<double>(low | (std::uint64_t(word()) << 32));
        check(std::isfinite(value), "nonfinite Stik endpoint");
        return value;
    }
    float scalar() {
        static_assert(std::numeric_limits<float>::is_iec559);
        float x = std::bit_cast<float>(word());
        check(std::isfinite(x) && std::abs(x) < 10, "invalid Stik scalar");
        return x;
    }
    V point() { return {scalar(), scalar(), scalar()}; }
};

struct Part {
    unsigned role;
    std::vector<V> rest;
    std::vector<std::vector<V>> delta;
};

void near(float x, float target, const char* label) {
    check(std::abs(x-target) < 2e-6f, label);
}

// Controls in metres, independent of the captured vertex witnesses.
void controls(unsigned frame, unsigned role, V origin, V up, const std::array<float,6>& weights) {
    if (frame == 7 || frame == 8) {
        if (role == 5)
            check(weights[0] > 0 && weights[2] < 0, "missing bank or steering");
        return;
    }
    constexpr std::array heights{0.f, 0.f, 0.f, .042f, .043f, .044f, .060f, 0.f, 0.f, 0.f};
    const float c = heights.at(frame);
    if (role == 1 || role == 2) {
        near(origin.x, role == 1 ? -.18f : .18f, "wrong main side");
        near(origin.y, -.22f + (frame == role ? .02f : 0.f), "main axle");
    } else if (role == 3) {
        near(origin.y, -.22f+c, "nose axle");
    } else if (role == 4) {
        near(weights[1], frame == 1 ? .2f : 0.f, "left strap");
        near(weights[4], frame == 2 ? .2f : 0.f, "right strap");
    } else if (role == 5) {
        near(origin.y + .1f*weights[1], -.22f+c, "nose slider plus shortening");
        if (c <= .043f) near(weights[3], 0, "premature bow");
        if (frame == 5) check(weights[3] > 0 && weights[3] < .15f, "missing bow");
        if (frame == 6) near(weights[3], .15f, "bow cap");
    } else if (role == 6) {
        near(up.y, 1.f-std::min(.043f,c)/.055f, "nose spring");
    }
}

Endpoint endpoint(Input& in, const std::vector<Endpoint>& previous) {
    Endpoint sample{in.word(), in.real(), in.real(), in.real(), in.real(), {in.real(),in.real(),in.real()}};
    const auto index = previous.size() % 6;
    const bool east = previous.size() % 12 < 6;
    constexpr std::array<unsigned,24> ticks{
        2125,2165,2168,2177,2213,2405, 2125,2166,2169,2178,2214,2406,
        2120,2160,2163,2172,2208,2400, 2123,2163,2166,2175,2211,2403};

    check(sample.tick == ticks.at(previous.size()), "wrong landing tick");
    check(sample.north > 10 && sample.north < 20 && sample.down > -.4 && sample.down < -.2 &&
          sample.phase >= 0 && sample.phase < 6.284 && (east ? sample.east < 0 : sample.east > 0) &&
          (!index || (east ? sample.east > previous.back().east : sample.east < previous.back().east)),
          "wrong landing trajectory");
    const auto [lo, hi] = std::minmax_element(sample.compression.begin(), sample.compression.end());
    check(*lo > -.12 && *hi < .04 && (index ? *hi > 0 : *hi < -.05) && (index != 5 || *lo > 0),
          "wrong landing contact");
    return sample;
}
} // namespace

Fixture read(const std::filesystem::path& path, bool landing) {
    std::ifstream file(path, std::ios::binary | std::ios::ate);
    auto size = file.tellg();
    check(size >= 48 && size <= 32*1024*1024, "invalid Stik file length");
    Bytes data(static_cast<size_t>(size));
    check(file.seekg(0).read(reinterpret_cast<char*>(data.data()), size) && file.peek() == EOF,
          "Stik file read failed");
    check(std::equal(data.begin(), data.begin()+8, landing ? "ORCLAND1" : "ORCSTIK1"), "wrong Stik format");
    Input in{View(data).subspan(40)};
    Fixture fixture;
    fixture.digest = sha256(in.bytes);
    constexpr char hex[] = "0123456789abcdef";
    for (int i = 0; i < 32; ++i)
        check(fixture.digest[2*i] == hex[data[i+8] >> 4] && fixture.digest[2*i+1] == hex[data[i+8] & 15],
              "Stik digest mismatch");

    const auto count = in.word(), poses = in.word();
    check(count == 135 && poses == (landing ? 24u : 10u), "unexpected Stik profile");
    unsigned total = 0;
    std::vector<Part> parts;
    std::array<unsigned,7> roles{};
    for (unsigned i = 0; i < count; ++i) {
        auto role = in.word(), n = in.word(), indices = in.word(), channels = in.word();
        check(role < roles.size() && channels == (role == 4 ? 6u : role == 5 ? 4u : 0u), "bad channel layout");
        check(n && n <= 300000-total && indices && indices%3 == 0 &&
              indices <= 600000-fixture.indices.size(), "bad Stik counts");
        ++roles[role];
        Part part{role, std::vector<V>(n), {}};
        for (auto& p : part.rest) p = in.point();
        for (unsigned j = 0; j < indices; ++j) {
            auto index = in.word();
            check(index < n, "Stik index outside surface");
            fixture.indices.push_back(total+index);
        }
        for (unsigned k = 0; k < channels; ++k) {
            auto& delta = part.delta.emplace_back(n);
            for (auto& d : delta) d = in.point();
        }
        total += n;
        parts.push_back(std::move(part));
    }
    check(roles == std::array<unsigned,7>{118,4,4,4,2,2,1} && total == 251158 && fixture.indices.size() == 529092,
          "incomplete Stik geometry");

    // Retain the comparison poses so we can check hold and release before any upload.
    for (unsigned frame = 0; frame < poses; ++frame) {
        std::array<V,3> axle{};
        if (landing) {
            auto sample = endpoint(in, fixture.landing);
            fixture.landing.push_back(sample);
            for (unsigned i = 0; i < axle.size(); ++i) {
                axle[i] = in.point();
                axle[i].y += float(std::max(0., sample.compression[i]));
            }
        }
        auto& vertices = fixture.frames.emplace_back();
        vertices.reserve(total);
        for (const auto& part : parts) {
            auto x = in.point(), y = in.point(), z = in.point(), origin = in.point();
            std::array<float,6> weights{};
            for (size_t k = 0; k < part.delta.size(); ++k) weights[k] = in.scalar();
            if (!landing) controls(frame, part.role, origin, y, weights);
            else if (part.role >= 1 && part.role <= 3)
                check((origin + axle[part.role-1]*-1).norm() < 2e-6f, "wrong landing axle");
            for (size_t j = 0; j < part.rest.size(); ++j) {
                V p = part.rest[j];
                for (size_t k = 0; k < part.delta.size(); ++k) p = p + part.delta[k][j]*weights[k];
                V q = x*p.x + y*p.y + z*p.z + origin;
                check(q.norm() < 1, "invalid Stik bounds");
                if (!part.delta.empty())
                    check((q + in.point()*-1).norm() < 2e-6f, "Stik vertex mismatch");
                vertices.push_back({q.x, q.y, q.z, float(part.role)});
            }
        }
    }
    check(in.bytes.empty(), "trailing Stik data");
    if (landing) {
        check(fixture.digest == "5d962b9cb05cd21f1ca5b67c250e94732d63a572992eae4d8b806118356c6ff6", "unreviewed landing payload");
        return fixture;
    }
    check(fixture.frames[7] == fixture.frames[8], "drifting held pose");
    check(fixture.frames.front() == fixture.frames.back(), "stale released pose");
    // This runner scores one reviewed stock installation. A newly signed but different
    // capture needs a new baseline even if its counts and flexible witnesses agree.
    check(fixture.digest == "c93a46a065dee6cb4b50649c0fdce7f08824bcc77ef1e0e9381549c98fd9ac52",
          "unreviewed Stik payload");
    return fixture;
}
} // namespace shadows::stik
