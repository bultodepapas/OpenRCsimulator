#pragma once

#include <algorithm>
#include <array>
#include <cmath>
#include <cstdint>
#include <limits>

namespace shadows::stik {
using Coord = std::array<float,3>;

struct Box {
    static constexpr float inf = std::numeric_limits<float>::infinity();
    Coord low{inf,inf,inf}, high{-inf,-inf,-inf};

    bool operator==(const Box&) const = default;
    bool empty() const { return low[0]>high[0]; }
    void include(Coord p) {
        for (unsigned i=0; i<3; ++i) {
            low[i]=std::min(low[i],p[i]);
            high[i]=std::max(high[i],p[i]);
        }
    }
    bool contains(Coord p) const {
        for (unsigned i=0; i<3; ++i)
            if (!(low[i]<=p[i] && p[i]<=high[i])) return false;
        return true;
    }
    Coord corner(unsigned mask) const {
        return {mask&1 ? high[0] : low[0],mask&2 ? high[1] : low[1],mask&4 ? high[2] : low[2]};
    }
    // Mirror the order of the vertex evaluator. Expand the product before
    // the sum to cover either fused or separately rounded arithmetic.
    void add(const Box& delta, float weight) {
        if (weight==0) return;
        for (unsigned i=0; i<3; ++i) {
            const float a = delta.low[i]*weight, b = delta.high[i]*weight;
            low[i] = std::nextafter(low[i]+std::nextafter(std::min(a,b),-inf),-inf);
            high[i] = std::nextafter(high[i]+std::nextafter(std::max(a,b),inf),inf);
        }
    }

    // For a fixed affine transform each row is monotone in each input.
    // Evaluate all corners using exactly the vertex path.
    template<class Transform>
    Box transformed(Transform transform) const {
        Box out;
        if (!empty()) {
            for (unsigned i=0; i<8; ++i) out.include(transform(corner(i)));
            for (unsigned i=0; i<3; ++i) {
                out.low[i]=std::nextafter(out.low[i],-inf);
                out.high[i]=std::nextafter(out.high[i],inf);
            }
        }
        return out;
    }
};

struct SurfaceExtent {
    Box box;
    std::uint32_t first{}, count{}; // Vertex span in the current roster.
    bool operator==(const SurfaceExtent&) const = default;
};

// Indexed by installation ordinal, never compacted when blades change.
using PoseBounds = std::array<SurfaceExtent,137+15>; // Include the impact reveals.

inline Box endpoints(const SurfaceExtent& old, const SurfaceExtent& current) {
    Box result = old.box;
    if (current.count) {
        result.include(current.box.low);
        result.include(current.box.high);
    }
    return result;
}
} // namespace shadows::stik
