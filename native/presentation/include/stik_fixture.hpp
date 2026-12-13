#pragma once
#include "stik_asset.hpp"
#include <array>
#include <cstdint>
#include <filesystem>
#include <string>
#include <vector>

// Offline comparison profile. Neither the installed aircraft format nor a live state provider.
namespace shadows::stik {
struct Endpoint {
    std::uint32_t tick;
    double north, east, down, phase;
    std::array<double,3> compression;
};
struct Fixture {
    std::vector<Endpoint> landing;
    std::string digest;
    std::vector<std::uint32_t> indices;
    std::vector<std::vector<Vertex>> frames;
};
Fixture read(const std::filesystem::path& path, bool landing = false);
} // namespace shadows::stik
