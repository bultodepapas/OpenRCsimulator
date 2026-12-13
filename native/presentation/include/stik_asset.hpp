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
    bool broken = false;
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
    static constexpr char digest[] = "a41e47290dbeadd42ccc05076b319d99295ede4cbfa2dd03dfba7ad8c48a8a73";
    std::span<const std::uint32_t> indices(bool broken = false) const;
    std::span<const Surface> surfaces(bool broken = false) const;
    void positions(const Pose& pose, std::vector<Vertex>& result) const;
};
} // namespace shadows::stik
