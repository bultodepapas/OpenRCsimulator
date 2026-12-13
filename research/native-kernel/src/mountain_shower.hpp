// Visual water in a distant mountain shower. Its slow passage is independent
// of precipitation at the pilot. Sunlight and viewing geometry are evaluated
// by the renderer using the same accepted presentation time.
#pragma once

#include "ambient_habitat.hpp"

namespace openrc::ambient_habitat {
inline double mountain_shower_strength(std::int64_t seed, double seconds) {
	// Same seed and accepted-tick domain as the native ambient scene host.
	if (seed < 0 || seed > UINT32_MAX || !std::isfinite(seconds) || seconds < 0.0 ||
		seconds > static_cast<double>(std::uint64_t{1} << 48) / 240.0)
		return 0.0;
	constexpr int ridge = 0x52494447;
	constexpr int interval = 720;
	const auto field_seed = static_cast<std::uint32_t>(seed);
	// Start the weather timeline in its second block. At the stock mountain
	// field a short flight then crosses the next shower after about a minute.
	constexpr int start_offset = interval + 15;
	const double shifted = seconds + start_offset + key(field_seed, ridge, 0, 0) % interval;
	const auto slot = static_cast<std::int64_t>(shifted / interval);
	const double start = 20.0 + key(field_seed, ridge, slot, 1) % 470;
	const double duration = 75.0 + key(field_seed, ridge, slot, 2) % 61;
	const double age = shifted - static_cast<double>(slot) * interval - start;
	// Each shoulder is 24 seconds. Dry gaps between slots also cover the
	// boundaries so cuts, holds and restoring time need no mutable RNG state.
	return smooth(std::min(age, duration - age) / 24.0);
}
} // namespace openrc::ambient_habitat
