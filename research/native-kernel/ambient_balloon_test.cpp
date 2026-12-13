// g++ -std=c++17 -O2 -ffp-contract=off ambient_balloon_test.cpp -o /tmp/ambient_balloon_test
#include "src/ambient_balloon.hpp"
#include <cassert>
#include <cmath>
#include <iostream>
#include <limits>

using ambient_balloon::AirSample;
using ambient_balloon::Director;

// Cross-check wind transport, not just two endpoints. An approach from
// any bearing must remain in the surveyed ellipse and drain without popping.
void route(double northward, double eastward, double start_n, double start_e, double seconds, bool edge = true) {
	Director b;
	const AirSample air{northward, eastward, 0, 1.225, 288.15};
	constexpr int64_t origin = (int64_t(1) << 54) + 17;
	assert(b.bind(origin, 4, 0, air));
	assert(b.skin() == 0 && b.present(0).glow == 0);
	assert(b.present(0).coverage == (edge ? 0.0 : 1.0));
	int samples = 0;
	auto sample = [&](double north, double east, double down, int64_t stamp) {
		++samples;
		assert(std::hypot((north - 520.0) / 135.0, east / 495.0) <= 1.002);
		assert(down < -90 && down > -115 && stamp - origin == samples * 12);
		return air;
	};
	const int64_t exit = int64_t(std::ceil(seconds * 240));
	for (int64_t t = 1; t < exit + 12; ++t) {
		assert(b.accept(origin + t, sample) && b.accept(origin + t, sample));
		const auto p = b.present(0.5);
		const double time = std::max(0.0, double(t) - 11.5) / 240.0;
		assert(std::abs(p.east - (start_e + eastward * time)) < 1e-7);
		assert(std::abs(p.north - (start_n + northward * time)) < 1e-7);
		const double fade = std::min(12.0, 48.0 / std::hypot(northward, eastward));
		if (time > fade && time < seconds - fade) assert(p.coverage == 1.0);
		if (edge && time > 0.0 && time < fade) assert(p.coverage > 0.0 && p.coverage < 1.0);
		if (time > seconds - fade && time < seconds) assert(p.coverage < 1.0 && p.coverage > 0.0);
		assert(b.present(0.5).coverage == p.coverage);
	}
	assert(samples == (exit + 11) / 12 && b.present(1).coverage < 1e-8);
	assert(!b.accept(origin + exit + 12, sample) && b.present(0).coverage == 0);
}

void calm() {
	Director b;
	AirSample air{0, 0, 0, 1.225, 288.15};
	assert(b.bind(0, 5, -1, air) && b.skin() == 5);
	auto sample = [&](double, double, double, int64_t) { return air; };
	assert(b.select_lod(48, 3) == 1 && b.select_lod(76, 3) == 2 && b.select_lod(52, 3) == 1);
	assert(b.select_lod(160, 3) == 2 && b.select_lod(224, 3) == 3 && b.select_lod(156, 3) == 2);
	assert(b.select_lod(205, 1) == 1 && b.select_lod(4, 3) == 0);
	double last_down = -105, min_height = 105, max_height = 105;
	int first_flame = -1, first_climb = -1;
	for (int t = 1; t <= 1800 * 240; ++t) {
		assert(b.accept(t, sample));
		const auto pose = b.present(0);
		assert(pose.north == 520 && pose.east == 245 && pose.swing_x == 0 && pose.swing_z == 0);
		assert(pose.down > -115 && pose.down < -90 && pose.coverage == 1);
		if (pose.flame > 0 && first_flame < 0) {
			first_flame = t;
			assert(pose.down > last_down); // Controller lights while still descending.
		}
		if (first_flame > 0 && first_climb < 0 && pose.down < last_down) first_climb = t;
		const int age = t - first_flame + 1;
		if (first_flame > 0) {
			if (age == 6) {
				assert(std::abs(pose.glow - 0.5) < 1e-12);
				const auto softened = b.present(0, -18, true);
				assert(softened.glow > 0 && softened.glow < 0.002 && softened.flame == 0);
			}
			if (age == 144) {
				const auto day = b.present(0, 35);
				const auto twilight = b.present(0, -0.5);
				const auto reduced = b.present(0, -18, true);
				assert(std::abs(day.glow - 0.10) < 1e-12 && std::abs(twilight.glow - 0.55) < 1e-12);
				assert(pose.glow == 1 && std::abs(reduced.glow - 0.32) < 1e-12);
				assert(day.flame == pose.flame && reduced.flame == 0 && day.down == reduced.down);
				assert(pose.flame >= 0.88 && pose.flame <= 1.0 && b.present(0).flame == pose.flame);
			}
			if (age == 960) assert(pose.glow == 1 && pose.flame == 0);
			if (age == 996) assert(std::abs(pose.glow - 0.5) < 1e-12);
			if (age == 1032) assert(pose.glow == 0 && pose.flame == 0);
		}
		assert(std::abs(pose.down - last_down) * 240.0 < 0.5);
		min_height = std::min(min_height, -pose.down);
		max_height = std::max(max_height, -pose.down);
		last_down = pose.down;
	}
	assert(min_height < 102.0 && max_height > 108.0);
	assert(first_climb > first_flame + 240); // Response follows buoyancy and inertia.
	assert(!b.accept(1800 * 240 + 2, sample) && b.present(0).coverage == 0);
	air.wind_e = 3;
	assert(b.bind(50, 0, -1, air));
	air.wind_e = -1.5;
	for (int t = 51; t < 62; ++t) assert(b.accept(t, sample));
	assert(!b.accept(62, sample));
	// Components of an exact 5 m/s meteorological wind may round up by one ULP.
	const double angle = 1.2 * std::acos(-1.0) / 180.0;
	assert(b.bind(0, 0, 0, {5 * std::cos(angle), 5 * std::sin(angle), 0, 1.225, 288.15}));
	air.wind_e = 5.01;
	assert(!b.bind(0, 0, 0, air));
	air.wind_e = 0.0;
	air.wind_down = -1;
	assert(!b.bind(0, 0, 0, air));
	air.wind_down = 0;
	air.density = std::numeric_limits<double>::quiet_NaN();
	assert(!b.bind(0, 0, 0, air));
	std::cout << "first burn " << first_flame << ", first climb " << first_climb << " ticks\n";
}

// The visual controller must stay in shot when air density changes the
// response to a four-second burn. Exercise a cold field and a high field.
void custom_air() {
	for (const AirSample air : {AirSample{0, 0, 0, 1.394365897, 253.15},
								AirSample{0, 0, 0, 0.6186035812, 298.15}}) {
		Director balloon;
		assert(balloon.bind(0, 0, 0, air));
		for (int t = 1; t <= 3600 * 240; ++t) {
			assert(balloon.accept(t, [&](double, double, double, int64_t) { return air; }));
			if (t % 12 == 0) {
				const auto p = balloon.present(0);
				assert(p.down < -80 && p.down > -145 && p.coverage == 1.0);
			}
		}
	}
}

int main() {
	route(0, 3, 520, -495, 330);
	route(0, -1.5, 520, 495, 660);
	route(-5, 0, 655, 0, 54);
	route(1, 0, 385, 0, 270);
	route(-0.25, 0, 520, 0, 540, false);
	// At 45 degrees the half-chord has equal north and east components.
	const double span = 1.0 / std::hypot(1.0 / 135.0, 1.0 / 495.0);
	route(2, -2, 520 - span, span, span);
	calm();
	custom_air();
	std::cout << "SC-BAL native corridor, drain, sampling, pulse and motion checks passed\n";
}
