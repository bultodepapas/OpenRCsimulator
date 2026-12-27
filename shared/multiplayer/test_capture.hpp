// MP-PUB test fixture only. No wall clock, wire identity or controls in a tape.
#pragma once

#include "pose.hpp"
#include <sstream>
#include <string>

namespace openrc::mp::fixture {

inline std::optional<Pose> row(const std::string &line) {
    std::istringstream input(line);
    std::int64_t tick;
    if (!(input >> tick) || tick < 0 || tick > UINT32_MAX) return std::nullopt;
    Pose p;
    p.tick = static_cast<std::uint32_t>(tick);
    for (double &v : p.position_m) if (!(input >> v)) return std::nullopt;
    for (double &v : p.attitude) if (!(input >> v)) return std::nullopt;
    if (!(input >> p.prop_rpm.emplace())) return std::nullopt;
    for (auto &v : p.surface_deg) if (!(input >> v.emplace())) return std::nullopt;
    input >> std::ws;
    if (!input.eof()) return std::nullopt;
    return p;
}

} // namespace openrc::mp::fixture
