// NK-11 research diagnostic: the guards' per-tick plan split by category (configuration_guard_profile,
// weather_guard_profile). Preparation-time and diagnostic code only; nothing here runs on the tick path.
#pragma once

#include <godot_cpp/variant/dictionary.hpp>
#include <godot_cpp/variant/string.hpp>
#include <godot_cpp/variant/variant.hpp>

#include <chrono>
#include <cstdint>
#include <string>
#include <utility>
#include <vector>

namespace nk {
namespace guard_profile {

// What a watch compares per tick: a container's identity and size, a scalar's bits or value, a packed array's bytes,
// or a Callable's identity.
inline const char *kind(const godot::Variant &expected, int64_t container_size) {
	if (container_size >= 0) return "container";
	switch (expected.get_type()) {
		case godot::Variant::CALLABLE: return "callable";
		case godot::Variant::PACKED_BYTE_ARRAY:
		case godot::Variant::PACKED_INT32_ARRAY:
		case godot::Variant::PACKED_INT64_ARRAY:
		case godot::Variant::PACKED_FLOAT32_ARRAY:
		case godot::Variant::PACKED_FLOAT64_ARRAY:
		case godot::Variant::PACKED_STRING_ARRAY: return "packed";
		default: return "scalar";
	}
}

// Nanoseconds per pass of `body` over `iterations` passes.
template <typename Body>
double timed(int64_t iterations, Body &&body) {
	const auto start = std::chrono::steady_clock::now();
	for (int64_t k = 0; k < iterations; ++k) body();
	return std::chrono::duration<double, std::nano>(std::chrono::steady_clock::now() - start).count() /
			static_cast<double>(iterations);
}

// Watch indices grouped by category name, in first-seen order.
struct Groups {
	std::vector<std::pair<std::string, std::vector<std::size_t>>> rows;
	void add(const std::string &name, std::size_t index) {
		for (auto &row : rows) {
			if (row.first == name) {
				row.second.push_back(index);
				return;
			}
		}
		rows.push_back({name, {index}});
	}
};

// One row per category: count, the whole watch per pass (match_ns) and its value read alone (read_ns).
template <typename Match, typename Read>
godot::Dictionary rows(const Groups &groups, int64_t iterations, Match &&match, Read &&read, bool &sink) {
	godot::Dictionary out;
	for (const auto &group : groups.rows) {
		godot::Dictionary row;
		row["count"] = static_cast<int64_t>(group.second.size());
		row["match_ns"] = timed(iterations, [&] { for (const std::size_t i : group.second) sink = match(i) && sink; });
		row["read_ns"] = timed(iterations, [&] {
			for (const std::size_t i : group.second) sink = read(i).get_type() != godot::Variant::OBJECT && sink;
		});
		out[godot::String(group.first.c_str())] = row;
	}
	return out;
}

} // namespace guard_profile
} // namespace nk
