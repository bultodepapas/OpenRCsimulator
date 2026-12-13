#pragma once
#include <array>
#include <cstdint>
#include <filesystem>
#include <memory>
#include <span>
#include <vector>

namespace shadows::stik {
struct Vertex {
    float x, y, z, role;
    bool operator==(const Vertex&) const = default;
};

struct Pose {
    std::array<float,4> degrees{}; // Right, left, elevator, rudder. Actual trailing edges.
    float throttle = .5f;
    float propeller = 0, steering = 0; // Signed display angles in radians.
    std::array<float,3> wheelAngle{}, compression{}; // Left, right, nose. Radians and metres.
    std::array<float,3> up{0,1,0}; // World up in aircraft model space.
};

struct Surface {
    std::uint32_t first, count;
    bool twoSided;
};

// Full opaque caster geometry in the model frame. No flight or pose tape dependency.
class Asset {
    struct Data;
    std::shared_ptr<const Data> data;
public:
    explicit Asset(const std::filesystem::path& source);
    static constexpr char digest[] = "027f0dd20fee1b251e7f6df8d329fbe38b7e8d4bf0033c1793cd6aef77c449a1";
    std::span<const std::uint32_t> indices() const;
    std::span<const Surface> surfaces() const;
    void positions(const Pose& pose, std::vector<Vertex>& result) const;
};
} // namespace shadows::stik
