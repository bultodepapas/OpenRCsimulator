// TPD-11. Offline checks of src/toy_drop.hpp: analytic falls, resting places, saved state and malformed input.
// Run through research/scenery/verify.sh, which repeats it under the address and undefined-behaviour sanitizers.
#include "src/toy_drop.hpp"

#include <cstdio>
#include <cstdlib>
#include <limits>

using namespace nk;
using namespace nk::toy;

namespace {
int checks = 0;

void check(bool ok, const char *what) {
	++checks;
	if (ok) return;
	std::printf("FAIL %s\n", what);
	std::exit(1);
}

Config config(std::vector<double> sizes, bool all = false, std::vector<double> solids = {}) {
	Config out;
	out.diameters = std::move(sizes);
	out.release_all = all;
	out.solids = std::move(solids);
	return out;
}

LakeTerrain pond() {
	LakeTerrain lake;
	lake.present = true;
	lake.shoreline = {-20, -20, 20, -20, 20, 20, -20, 20};
	lake.bank = {-24, -24, 24, -24, 24, 24, -24, 24};
	lake.profile_inset = {0.0, 4.0};
	lake.profile_depth = {0.0, 1.0};
	lake.water_level_down = 0.3;
	const double box[4] = {-24, 24, -24, 24};
	std::copy_n(box, 4, lake.bank_aabb);
	return lake;
}

struct Flight {
	Drop drop;
	int events = 0;

	explicit Flight(Config c) { check(*drop.configure(std::move(c)) == '\0', "configures"); }

	void run(int ticks) {
		for (int i = 0; i < ticks; ++i) {
			const int found = drop.advance(drop.current_tick() + 1, nullptr, 0);
			check(found >= 0, "tick accepted");
			events |= found;
		}
	}

	void drop_from(double n, double e, double height, double vn = 0.0, double vd = 0.0) {
		check(drop.press(drop.current_tick()), "press");
		run(int(kOpenTicks));
		const double outlet[6] = {n, e, -height, vn, 0.0, vd};
		check(drop.release(drop.current_tick(), outlet, 6, true) == 1, "release");
	}

	std::vector<double> row(int slot = 0) const {
		std::vector<double> all(drop.poses_size());
		drop.poses(all.data());
		return {all.begin() + kPoseHead + slot * kPoseStride, all.begin() + kPoseHead + (slot + 1) * kPoseStride};
	}

	std::vector<uint8_t> save() const {
		std::vector<uint8_t> out(drop.snapshot_size());
		drop.snapshot(out.data());
		return out;
	}
};

// An open canopy settles where weight equals drag; the exact split has a small, known offset at this tick length.
void settling() {
	for (const double size : {0.35, 0.55, 0.80}) {
		Flight flight(config({size}));
		flight.drop_from(0, 0, 150, 20, -2);
		flight.run(12 * 240);
		const auto row = flight.row();
		const double speed = (row[16] - row[13]) / kH;
		const double expected = std::sqrt(2.0 * kMass * kGravity / (kWeatherSeaDensity * kOpenCd * kPi * size * size / 4.0));
		check(std::fabs(speed - expected) < 0.002, "terminal speed");
		check(row[0] == AIR && flight.events == E_OPENED, "opens once and still falls");
	}
}

// Before it opens the toy is a small dense body: the first tenth of a second follows y = g t^2 / 2 to a millimetre.
void free_fall() {
	Flight flight(config({0.55}));
	flight.drop_from(0, 0, 100);
	flight.run(24);
	const double t = 24 * kH;
	check(std::fabs(flight.row()[16] - (-100.0 + 0.5 * kGravity * t * t)) < 0.001, "free fall");
}

void places() {
	Flight ground(config({0.55}));
	ground.drop_from(0, 0, 3);
	ground.run(10 * 240);
	check(ground.row()[0] == GROUND && ground.row()[16] == -kProbe, "rests on the datum");

	Config wet = config({0.55});
	wet.lake = pond();
	wet.air.uniform = weather_uniform(3.0, 180.0, 0, 0, 4, 12, 2, false, false, 0, kWeatherSeaDensity, 1);
	Flight water(std::move(wet));
	water.drop_from(0, 0, 3);
	water.run(4 * 240);
	const auto early = water.row();
	check(early[0] == WATER && std::fabs(early[16] + kProbe - 0.3) < 1e-12, "floats at the water level");
	water.run(4 * 240);
	check(water.row()[14] > early[14] + 0.3, "drifts downwind");
	water.run(400 * 240);
	check(water.row()[14] < 20.0, "stops at the shore");

	const std::vector<double> box = {BOX, 0, 0, -2, 2, 2, 2, 0, 1, 0, 0, S_VEHICLE};
	Flight roof(config({0.55}, false, box));
	roof.drop_from(0.5, 0.5, 8);
	roof.run(10 * 240);
	check(roof.row()[0] == REST && std::fabs(roof.row()[16] + 4.0 + kProbe) < 1e-4, "rests on a box");
	const int32_t gone[] = {-5, 0, 9};
	roof.drop.set_gone(gone, 3);
	roof.run(1);
	check(roof.row()[0] == AIR && (roof.events & E_SLIPPED), "a broken box lets go");
	roof.run(10 * 240);
	check(roof.row()[0] == GROUND, "and the toy reaches the ground");
}

void saved() {
	Flight whole(config({0.35, 0.55, 0.80, 0.55}, true)), split(config({0.35, 0.55, 0.80, 0.55}, true));
	check(whole.drop.press(0), "press");
	for (int tick = 1; tick < 2400; ++tick) {
		whole.run(1);
		if (tick > 180) split.run(1);
		if (whole.drop.next_due() == tick) {
			const double outlet[6] = {tick * 0.1, 0, -8, 20, 0, 0};
			check(whole.drop.release(tick, outlet, 6, true) == 1, "release");
			if (tick > 180) check(split.drop.release(tick, outlet, 6, true) == 1, "release");
		}
		if (tick == 180) {
			const auto bytes = whole.save();
			check(split.drop.restore(bytes.data(), bytes.size()) && split.save() == bytes, "restores");
		}
	}
	check(whole.save() == split.save(), "a restored flight ends in the same bytes");

	// Any changed or shortened copy is either refused, changing nothing, or flies on without undefined behaviour.
	const auto bytes = whole.save();
	const int64_t values[] = {0, -1, 5, 99, std::numeric_limits<int64_t>::min(), std::numeric_limits<int64_t>::max(),
		0x7ff8000000000000, 0x7fefffffffffffff};
	int refused = 0;
	for (std::size_t at = 0; at < bytes.size(); at += 8) {
		for (const int64_t value : values) {
			auto bad = bytes;
			std::memcpy(bad.data() + at, &value, 8);
			Flight other(config({0.35, 0.55, 0.80, 0.55}, true));
			const auto before = other.save();
			if (!other.drop.restore(bad.data(), bad.size())) {
				++refused;
				check(other.save() == before, "a refused copy changes nothing");
				continue;
			}
			std::vector<double> rows(other.drop.poses_size());
			other.drop.poses(rows.data());
			for (int i = 0; i < 20 && other.drop.advance(other.drop.current_tick() + 1, nullptr, 0) >= 0; ++i) {
			}
		}
	}
	for (std::size_t size = 0; size < bytes.size(); size += 5) {
		if (size == kHeaderBytes) continue;
		check(!whole.drop.restore(bytes.data(), size), "refuses a short copy");
	}
	check(refused > 300 && whole.save() == bytes, "most changes are refused");
}

void malformed() {
	const double inf = kInf, nan = kNan;
	Drop drop;
	check(drop.advance(1, nullptr, 0) == -1 && !drop.press(0), "an unconfigured law refuses");
	std::vector<double> rows(drop.poses_size());
	drop.poses(rows.data());
	for (auto sizes : {std::vector<double>{}, {0.35, 0.35, 0.35, 0.35, 0.35}, {0.5}, {nan}}) {
		check(*drop.configure(config(sizes)) != '\0', "refuses sizes");
	}
	for (const double scale : {nan, inf, 0.0, 5.1}) {
		Config c = config({0.35});
		c.pod_scale = scale;
		check(*drop.configure(std::move(c)) != '\0', "refuses the pod scale");
	}
	for (const int64_t start : {int64_t(-1), kTickLimit}) {
		Config c = config({0.35});
		c.start_tick = start;
		check(*drop.configure(std::move(c)) != '\0', "refuses the start tick");
	}
	const std::vector<double> solid = {ROOF, 0, 0, -3, 5, 2, 4, 0, 1, 1, 1, S_ROOF};
	check(*drop.configure(config({0.35}, false, solid)) == '\0', "accepts a roof");
	for (std::size_t at = 0; at < solid.size(); ++at) {
		for (const double value : {nan, inf, -inf, 1e300, -1e300}) {
			auto bad = solid;
			bad[at] = value;
			const bool ready = *drop.configure(config({0.35}, false, bad)) == '\0';
			check(!ready || at == 3 || at == 5 || at == 9 || at == 10, "refuses a solid");
		}
	}
	check(*drop.configure(config({0.35}, false, {1, 2, 3})) != '\0' && !drop.press(0), "a refused law stays empty");

	Flight flight(config({0.35}, false, solid));
	check(flight.drop.press(0), "press");
	flight.run(int(kOpenTicks));
	for (int at = 0; at < 6; ++at) {
		for (const double value : {nan, inf, 1e6, -1e300}) {
			double outlet[6] = {0, 0, -10, 0, 0, 0};
			outlet[at] = value;
			check(flight.drop.release(kOpenTicks, outlet, 6, true) == -1, "refuses the outlet");
		}
	}
	const double edge[6] = {kReach, -kReach, -kReach, kReach, kReach, kReach};
	check(flight.drop.release(kOpenTicks, edge, 5, true) == -1 && flight.drop.release(kOpenTicks, edge, 6, true) == 1, "edge");
	flight.run(240);

	Config gusty = config({0.35});
	gusty.carried = true;
	gusty.air.turbulent = true;
	Drop windy;
	check(*windy.configure(std::move(gusty)) == '\0', "turbulent");
	double window[7] = {1, 1, 1, 2, 2, 2, 0};
	const double seat[6] = {0, 0, -10, 20, 0, 0};
	Vec3 force;
	check(windy.advance(1, window, 6) == -1 && windy.advance(1, nullptr, 0) == -1, "refuses a missing window");
	check(!windy.carried_load(0, seat, 6, nullptr, 0, force) && windy.carried_load(0, seat, 6, window, 7, force), "load window");
	window[2] = nan;
	check(windy.advance(1, window, 7) == -1, "refuses a broken window");
}

void carried() {
	Config c = config({0.55, 0.55, 0.55});
	c.carried = true;
	Drop drop;
	check(*drop.configure(std::move(c)) == '\0' && std::fabs(drop.carried_mass() - 0.21) < 1e-15, "mass aboard");
	Vec3 force;
	const double level[6] = {0, 0, -50, 20, 0, 0}, pulled[6] = {0, 0, -50, 20, 0, -2.0 * kGravity * kH};
	check(drop.carried_load(0, level, 6, nullptr, 0, force) && std::fabs(force[2] - 0.21 * kGravity) < 1e-9 &&
			std::fabs(force[0] + 0.5 * kWeatherSeaDensity * kPodCda * 400.0) < 1e-3, "weight and drag");
	check(drop.advance(1, nullptr, 0) == 0 && drop.carried_load(1, pulled, 6, nullptr, 0, force) &&
			std::fabs(force[2] - 3.0 * 0.21 * kGravity) < 0.005, "3 g");
}
} // namespace

int main() {
	free_fall();
	settling();
	places();
	saved();
	malformed();
	carried();
	std::printf("Toy drop: %d checks passed\n", checks);
}
