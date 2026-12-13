// g++ -std=c++17 -O2 -ffp-contract=off ambient_balloon_test.cpp -o /tmp/ambient_balloon_test
#include "src/ambient_balloon.hpp"
#include <cassert>
#include <cmath>
#include <iostream>
#include <limits>

using ambient_balloon::AirSample;
using ambient_balloon::Director;

void route(double wind, int64_t exit) {
	Director b;
	const AirSample air{0, wind, 0, 1.225, 288.15};
	// The delayed cursor must retain fractional precision even after 2^53 ticks.
	constexpr int64_t origin = (int64_t(1) << 54) + 17;
	assert(b.bind(origin, 4, 0, air));
	assert(b.skin() == 0 && b.present(0).glow == 0);
	int samples = 0;
	auto sample = [&](double north, double east, double down, int64_t stamp) {
		++samples;
		assert(north == 520 && std::abs(east) <= 495.2 && down < -101 && down > -109);
		assert(stamp - origin == samples * 12);
		return air;
	};
	for (int64_t t = 1; t < exit + 12; ++t) {
		assert(b.accept(origin + t, sample));
		assert(b.accept(origin + t, sample));
		const auto pose = b.present(0.5);
		const double expected = Director::start_east(wind) + wind * std::max(0.0, double(t) - 11.5) / 240.0;
		assert(std::abs(pose.east - expected) < 1e-8);
		assert(pose.north == 520);
	}
	assert(samples == (exit + 11) / 12);
	assert(b.present(1).coverage < 1e-12);
	assert(!b.accept(origin + exit + 12, sample));
	assert(b.present(0).coverage == 0);
}

void calm() {
	Director b;
	AirSample air{0, 0, 0, 1.225, 288.15};
	assert(b.bind(0, 5, -1, air) && b.skin() == 5);
	auto sample = [&](double, double, double, int64_t) { return air; };
	assert(b.select_lod(48, 3) == 1 && b.select_lod(76, 3) == 2 && b.select_lod(52, 3) == 1);
	assert(b.select_lod(160, 3) == 2 && b.select_lod(224, 3) == 3 && b.select_lod(156, 3) == 2);
	assert(b.select_lod(205, 1) == 1 && b.select_lod(4, 3) == 0);
	double last_down = -105;
	int first_flame = -1, first_climb = -1;
	for (int t = 1; t <= 1800 * 240; ++t) {
		assert(b.accept(t, sample));
		const auto pose = b.present(0);
		assert(pose.north == 520 && pose.east == 245 && pose.swing_x == 0 && pose.swing_z == 0);
		assert(pose.down > -109 && pose.down < -101 && pose.coverage == 1);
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
		last_down = pose.down;
	}
	assert(first_climb > first_flame + 240); // Response follows buoyancy and inertia.
	assert(!b.accept(1800 * 240 + 2, sample) && b.present(0).coverage == 0);
	air.wind_e = 3;
	assert(b.bind(50, 0, -1, air));
	air.wind_e = -1.5;
	for (int t = 51; t < 62; ++t) assert(b.accept(t, sample));
	assert(!b.accept(62, sample));
	air.density = std::numeric_limits<double>::quiet_NaN();
	assert(!b.bind(0, 0, 0, air));
	std::cout << "first burn " << first_flame << ", first climb " << first_climb << " ticks\n";
}

int main() {
	route(3.0, 59200);
	route(-1.5, 118400);
	calm();
	std::cout << "SC-BAL native corridor, drain, sampling, pulse and motion checks passed\n";
}
