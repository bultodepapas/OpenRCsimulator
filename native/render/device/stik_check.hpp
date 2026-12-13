#pragma once
#include "stik_fixture.hpp"
#include <span>

namespace shadows::stik {
Fixture articulate(const std::filesystem::path& path, bool sided, bool apron);
struct View {
    float light_x, light_y, center, width, lift, heading, travel, altitude = 0, slope = 0, fade = 0;
};
View view(const Fixture& fixture, unsigned pose, unsigned orientation);
float fitApron(const Fixture&, unsigned pose, View view, unsigned sample, bool noBackup);
struct FadePair {
    std::vector<float> rgb;
    void check(unsigned sample, std::span<const float> color);
};
void compare(const Fixture& fixture, unsigned pose, View view, unsigned stamp, unsigned subpixelBits,
             std::span<const float> depth, std::span<const float> diagnostics,
             std::span<const float> color, const std::filesystem::path& directory,
             std::span<const float> actorDepth);
} // namespace shadows::stik
