#pragma once
#include "stik_bounds.hpp"
#include <array>
#include <cstdint>
#include <filesystem>
#include <memory>
#include <optional>
#include <span>
#include <vector>

namespace shadows::stik {
struct Vertex {
    float x, y, z, role;
    bool operator==(const Vertex&) const = default;
};

// Test the CG-relative flight tile before the draw. A conservative box
// may cross a border even when every vertex is safe.
inline bool fitsFlightMap(const PoseBounds& bounds, std::span<const Vertex> points, double lx, double ly) {
    auto inside = [=](Coord p) {
        return std::abs(p[0]*ly-p[1]*lx)<=.99 && std::abs(p[2])<=.99 &&
               std::abs(p[0]*lx+p[1]*ly)<1.99;
    };
    size_t base = 0;
    for (const auto& surface : bounds) {
        if (!surface.count) continue;
        if (surface.first!=base || surface.count>points.size()-base || surface.box.empty()) return false;
        for (unsigned c=0; c<8; ++c) {
            if (inside(surface.box.corner(c))) continue;
            for (auto p : points.subspan(base,surface.count))
                if (!inside({p.x,p.y,p.z})) return false;
            break;
        }
        base += surface.count;
    }
    return base!=0 && base==points.size();
}

struct Pose {
    std::array<float,4> degrees{}; // Right, left, elevator, rudder. Actual trailing edges.
    float throttle = .5f;
    float propeller = 0, steering = 0; // Signed display angles in radians.
    std::array<float,3> wheelAngle{}, compression{}; // Left, right, nose. Radians and metres.
    std::array<float,3> up{0,1,0}; // World up in aircraft model space.
    bool broken = false;
    bool impact = false; // The detected endpoint can exceed the flying gear limit.
    bool operator==(const Pose&) const = default;
};

struct Surface {
    std::uint32_t first, count;
    bool twoSided;
    std::uint16_t slot = UINT16_MAX; // Stable installation ordinal before roster compaction.
    std::uint8_t owner{}; // Core or released wreck body for this draw range.
    bool operator==(const Surface&) const = default;
};

// Full opaque caster geometry in the model frame. No flight or pose tape dependency.
class Asset {
    friend class WreckMesh;
    Vertex hingeTab(Vertex point, unsigned index, const Pose& pose) const;
    struct Data;
    std::shared_ptr<const Data> data;
public:
    // A camera-only installation skips the rest and blend bounds.
    explicit Asset(const std::filesystem::path& source, bool bounds = true);
    static constexpr char digest[] = "a41e47290dbeadd42ccc05076b319d99295ede4cbfa2dd03dfba7ad8c48a8a73";
    std::span<const std::uint32_t> indices(bool broken = false) const;
    std::span<const Surface> surfaces(bool broken = false) const;
    void validate(const Pose& pose) const;
    std::optional<PoseBounds> evaluate(const Pose&, std::vector<Vertex>&) const;
    PoseBounds positions(const Pose& pose, std::vector<Vertex>& result) const {
        return evaluate(pose,result).value();
    }
};
} // namespace shadows::stik
