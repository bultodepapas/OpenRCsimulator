#pragma once

#include <cstdint>
#include <filesystem>
#include <vector>

namespace shadows {

// Detached metres in render coordinates. Light points towards the source.
struct Point { double x, y, z; };
struct Triangle {
    std::uint32_t id;
    bool casts;
    Point a, b, c;
};
struct Frame {
    std::uint64_t epoch, sequence, tick;
    Point light;
    std::vector<Triangle> triangles;
};
struct Tape { std::vector<Frame> frames; };

Tape load_tape(const std::filesystem::path& path);
} // namespace shadows
