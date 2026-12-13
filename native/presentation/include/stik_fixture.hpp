#pragma once
#include <cstdint>
#include <filesystem>
#include <string>
#include <vector>

// Offline comparison profile. Neither the installed aircraft format nor a live state provider.
namespace shadows::stik {
struct Vertex {
    float x, y, z, role;
    bool operator==(const Vertex&) const = default;
};
struct Fixture {
    std::string digest;
    std::vector<std::uint32_t> indices;
    std::vector<std::vector<Vertex>> frames;
};
Fixture read(const std::filesystem::path& path);
} // namespace shadows::stik
