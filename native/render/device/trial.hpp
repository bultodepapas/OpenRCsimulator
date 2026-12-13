#pragma once
#include "scene_v1.hpp"
#include "extent.hpp"
#include "stik_check.hpp"
#include <string_view>
#include <algorithm>
#include <array>
#include <cmath>
#include <iostream>
#include <stdexcept>

namespace shadows::lab {
struct Draw {
    float vertices[3][4], light[4], eye[4];
    uint32_t flags[4];
    float inset[4];
};
constexpr size_t maxProbes = 7;
using Readback = std::array<float, 8 * maxProbes>;

struct Probe {
    int x, y, id;
    bool blocked;
    bool edge = false;
};

struct Trial {
    Draw draw{};
    std::vector<Probe> probes;
    Trial() = default;
    Trial(const Frame &frame, uint32_t index, uint32_t view) {
        const bool close = view == 2, low = index == 15;
        if (std::abs(frame.light.z) > 1e-9 || frame.light.y < 0.08)
            throw std::runtime_error("unsupported light in shelter tape");
        draw.light[0] = float(frame.light.x);
        draw.light[1] = float(frame.light.y);
        draw.light[2] = 32;
        draw.light[3] = 128;
        auto &eye = draw.eye;
        eye[0] = low ? float(4 - 4 * frame.light.x / frame.light.y) : 0;
        eye[1] = low || close ? 4 : 0;
        eye[2] = (view == 1 ? -1.f : 1.f) / (close ? 5 : 32);
        eye[3] = eye[2] * outputWidth / outputHeight;
        probes.reserve(maxProbes);
        auto probe = [this, &eye](double x, double z, int id, bool blocked) {
            probes.push_back({int((0.5 + (x - eye[0]) * eye[2]) * outputWidth),
                              int((0.5 + (z - eye[1]) * eye[3]) * outputHeight), id, blocked});
        };
        // Independent answers for the frozen shelter tape. All checks lie
        // inside a face, well clear of triangle or shadow-boundary ties.
        if (!low && !close) {
            probe(2, 0.125, 2, index == 0 || index == 2 || index == 10 || index == 11 || index == 14);
            probe(0, 0.125, 1, true);
            probe(-4.5, 4.5, 4, false);
            // Just inside the eave and on the newly exposed runway beyond it.
            const bool crossing = (index >= 3 && index <= 5) || (index >= 7 && index <= 9);
            probe(2, 1.875, 2, crossing);
            probe(0, 2.125, 1, crossing);
        }
        probe(eye[0], 4.125, 1, index == 1 || index == 6 || low);
        probe(eye[0] - 2, 4.125, 1, false);
        // In the 5 m view sample 1.5 pixels inside the s=4 wing.
        if (close)
            probes.push_back({outputWidth/2, outputHeight/2-outputWidth/5+1, 1, true, true});
        if (probes.size() > maxProbes)
            throw std::runtime_error("probe budget exceeded");
        for (const auto &tri : frame.triangles) {
            if (tri.id > 4 || tri.a.y != tri.b.y || tri.a.y != tri.c.y)
                throw std::runtime_error("unsupported fixture primitive");
            for (auto p : {tri.a, tri.b, tri.c}) {
                if (std::abs(p.x * frame.light.y - p.y * frame.light.x) > 15.9 || std::abs(p.z) > 15.9 ||
                    std::abs(p.x * frame.light.x + p.y * frame.light.y) > 63.9)
                    throw std::runtime_error("outside fixed shadow volume");
            }
        }
    }

    // The fixture moves one rigid wing. Bound every vertex in light space
    // before withdrawing any of its triangles from the world pass.
    void fit_actor(const Frame &frame, double span) {
        double left = 1e9, right = -1e9, bottom = 1e9, top = -1e9;
        for (const auto &t : frame.triangles) {
            if (t.id != 3 || !t.casts) continue;
            for (auto p : {t.a, t.b, t.c}) {
                const double u = p.x * frame.light.y - p.y * frame.light.x;
                left = std::min(left, u);
                right = std::max(right, u);
                bottom = std::min(bottom, p.z);
                top = std::max(top, p.z);
            }
        }
        if (left > right) return;
        if (std::max(right - left, top - bottom) > span * (1 - 4.0 / 512))
            return; // Leave every triangle in the world pass.
        draw.inset[0] = float((left + right) * 0.5);
        draw.inset[1] = float((bottom + top) * 0.5);
        draw.inset[2] = float(span);
    }

    // Trace through the centre of the world texel addressed by this camera pixel.
    // Only horizontal, axis-aligned rectangular pairs occur in the pinned shelter.
    double world_depth(const Frame& frame, Probe p, bool snap) const {
        const double x = draw.eye[0] + ((p.x+.5)/outputWidth-.5)/draw.eye[2];
        const double z = draw.eye[1] + ((p.y+.5)/outputHeight-.5)/draw.eye[3];
        const auto light = frame.light;
        const double height = p.id == 2 ? 2. : p.id == 4 ? .01 : 0.;
        auto centre = [](double u) { return (std::floor(u*32)+.5)/32; };
        const double u = centre(x*light.y-height*light.x), v = centre(z);
        double nearest = 1;
        for (const auto& t : frame.triangles) {
            if (!t.casts || (draw.inset[2] > 0 && t.id == 3)) continue;
            const double y = t.a.y, left = std::min({t.a.x,t.b.x,t.c.x}), right = std::max({t.a.x,t.b.x,t.c.x});
            // A rasterizer may interpolate from endpoints snapped to 1/256 texel.
            // The world projection has 32 texels per metre. Keep vertex Z unchanged.
            auto projected = [&](double edge) {
                const double q = edge*light.y-y*light.x;
                return snap ? std::round(q*8192)/8192 : q;
            };
            const double a = projected(left), b = projected(right);
            if (u < a || u > b || v < std::min({t.a.z,t.b.z,t.c.z}) || v > std::max({t.a.z,t.b.z,t.c.z})) continue;
            const double hit = left+(right-left)*(u-a)/(b-a);
            nearest = std::min(nearest,.5-(hit*light.x+y*light.y)/128);
        }
        return nearest;
    }

    void check(const Frame& frame, const float *pixels, bool off, bool dark) const {
        for (const auto &p : probes) {
            const float visibility = off || !p.blocked ? 1.f : (p.edge && draw.flags[2] ? 0.5f-1.5f*5*32/outputWidth : 0.f);
            const float gray = .125f + (dark ? 0.f : 1.f - draw.inset[3] * (1.f - visibility));
            const std::array expected = p.id == 4 ? std::array{1.f, 0.f, 0.f} : std::array{gray, gray, gray};
            std::cout << " p" << p.x << ',' << p.y << "=" << p.id << ',' << pixels[0] << ',' << pixels[4] << ','
                      << pixels[5];
            if (pixels[3] != float(16 * draw.flags[1] + p.id))
                throw std::runtime_error("wrong surface or stale stamp");
            for (int i = 0; i < 3; ++i)
                if (!(std::abs(pixels[i] - expected[i]) < 1e-5f))
                    throw std::runtime_error("linear light mismatch");
            if (!(pixels[4] >= 0 && pixels[4] <= 1 && std::abs(pixels[5] - visibility) < 1e-5f))
                throw std::runtime_error("depth or visibility mismatch");
            const double ideal = off ? 1. : world_depth(frame,p,false);
            const double raster = off ? 1. : world_depth(frame,p,true);
            if (!(std::min(std::abs(pixels[4]-ideal),std::abs(pixels[4]-raster)) < 2e-6))
                throw std::runtime_error("world depth mismatch");
            pixels += 8;
        }
        std::cout << '\n';
    }
};

inline std::vector<uint32_t> mesh_indices(const stik::Fixture& model, bool omitWire, uint32_t& shadowIndices) {
    auto ids = model.indices;
    shadowIndices = uint32_t(ids.size());
    if (omitWire) {
        // Only move complete triangles inside the straight wire segment to the
        // end of this fault draw. Leave the wheel, axle stub and collar intact.
        const auto &rest = model.frames.front();
        std::vector<uint32_t> wire;
        ids.clear();
        for (auto it = model.indices.begin(); it != model.indices.end(); it += 3) {
            const bool inside = std::all_of(it, it+3, [&](uint32_t index) {
                auto p = rest[index];
                return p.role == 5 && p.y > -.208f && p.y < -.146f;
            });
            auto &target = inside ? wire : ids;
            target.insert(target.end(), it, it+3);
        }
        if (wire.empty()) throw std::runtime_error("wire control has no faces");
        shadowIndices = uint32_t(ids.size());
        ids.insert(ids.end(), wire.begin(), wire.end());
    }
    const auto n = uint32_t(model.frames.front().size());
    ids.insert(ids.end(), {n, n+1, n+2, n, n+2, n+3});
    return ids;
}

inline bool prepare(Trial& trial, stik::View& projection, const Frame& frame,
                    const stik::Fixture* model, unsigned i, unsigned view, unsigned stamp,
                    std::string_view mode, std::string_view fault) {
    const bool split = mode == "split" || mode == "half" || mode == "undersized";
    if (model) {
        projection = stik::view(*model, i, view);
        auto &draw = trial.draw;
        draw.light[0] = projection.light_x;
        draw.light[1] = projection.light_y;
        draw.light[2] = 2;
        draw.light[3] = 4;
        draw.vertices[0][0] = projection.heading;
        draw.vertices[0][1] = projection.lift;
        draw.vertices[0][2] = fault == "stale" ? 0 : projection.travel;
        draw.vertices[0][3] = projection.width;
        draw.vertices[1][0] = outputWidth;
        draw.vertices[1][1] = outputHeight;
        draw.eye[0] = projection.center;
        draw.eye[2] = 1 / projection.width;
        draw.eye[3] = draw.eye[2] * outputWidth / outputHeight;
    } else {
        trial = Trial(frame, i, view);
        if (split) trial.fit_actor(frame, mode == "undersized" ? 1.0 : 3.0);
    }
    const bool actorPass = trial.draw.inset[2] > 0;
    const bool wing = i != 12 && i != 13;
    if (actorPass != (split && mode != "undersized" && wing))
        throw std::runtime_error("wrong actor pass on eligibility change");
    trial.draw.inset[3] = mode == "half" ? 0.5f : 1.f;
    trial.draw.flags[1] = stamp;
    trial.draw.flags[2] = mode == "pcf" || fault == "color";
    trial.draw.flags[3] = fault == "strut" && i == 1 ? 2u : unsigned(fault == "flip" || fault == "wheel");
    return actorPass;
}
} // namespace shadows::lab
