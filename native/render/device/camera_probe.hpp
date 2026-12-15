#pragma once
#include "trial.hpp"

namespace shadows::lab {
// Render once with the checked flight camera, before the first real image.
// The witness row is independent of the aircraft, light and shadow maps.
struct CameraProbe {
    static constexpr int x = outputWidth/2+16, y = outputHeight/2;
    static constexpr unsigned pixels = 16;
    static constexpr size_t bytes = 256; // Aligned Metal blit row.
    static constexpr double tolerance = .00002;
    static bool distinguishable(unsigned bits) {
        // Reserve a full error interval around each hypothesis. For finer
        // grids keep the original snapped reference, without a probe claim.
        return std::ldexp(.375*.125,-int(std::min(bits,24u)))>2*tolerance;
    }
    Draw draw{};
    stik::Fixture geometry;
    float offset;

    explicit CameraProbe(unsigned bits) : offset(std::ldexp(.375f,-int(std::min(bits,24u)))) {
        if (!distinguishable(bits)) throw std::runtime_error("ambiguous camera probe precision");
        // One unit per pixel. Look down from +Y, with depth .5-y/4.
        draw.vertices[0][0] = 1;
        draw.vertices[0][3] = draw.vertices[1][0] = outputWidth;
        draw.vertices[1][1] = outputHeight;
        draw.vertices[1][2] = 2;
        draw.vertices[2][0] = 1;
        draw.eye[2] = 1.f/outputWidth;
        draw.eye[3] = 1.f/outputHeight;
        draw.light[1] = 1;
        draw.light[2] = 2;
        draw.light[3] = 4;
        draw.flags[1] = 1;
        auto& points = geometry.frames.emplace_back();
        for (unsigned i=0; i<4; ++i) {
            const float role = float(i+1);
            const bool vertical = i>=2;
            const float h = i%2 ? -.5f : .5f;
            const float u = 16+4*i+(vertical ? 0 : offset);
            const float v = vertical ? -offset : 0;
            points.push_back({u,h,v,role});
            points.push_back({u+2,vertical ? h : -h,v,role});
            points.push_back({u,vertical ? -h : h,v+2,role});
            geometry.indices.insert(geometry.indices.end(),{3*i,3*i+1,3*i+2});
        }
    }

    stik::EyePlane classify(std::span<const float> row) const {
        if (row.size()!=2*pixels) throw std::runtime_error("missing camera depth probe");
        bool snapped = true, projected = true;
        for (unsigned i=0; i<4; ++i) {
            if (row[8*i]!=17+i) throw std::runtime_error("wrong camera depth probe role");
            // Half a pixel along a two-pixel ramp, displaced by 3/8 of
            // one subpixel. Opposite slopes expose any constant offset.
            const double slope = i%2 ? -.125 : .125;
            const double fixed = .5-.5*slope;
            const double original = fixed+(i>=2 ? offset : -offset)*slope;
            const float depth = row[8*i+1];
            snapped &= std::abs(depth-fixed)<tolerance;
            projected &= std::abs(depth-original)<tolerance;
        }
        if (snapped==projected) throw std::runtime_error("inconclusive camera depth probe");
        return snapped ? stik::EyePlane::Snapped : stik::EyePlane::Projected;
    }
};
} // namespace shadows::lab
