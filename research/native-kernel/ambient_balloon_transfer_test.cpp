// SC-BAL-02. Standalone C++17 regression for the locked Club reference pass.
#include "src/ambient_balloon_transfer.hpp"
#include <cassert>
#include <iostream>
#include <set>

using namespace ambient_balloon;

constexpr int64_t birth = (int64_t(1) << 54) + 17;
constexpr int64_t first = 110720, length = 7680, delay = 12, repeat = 150720;
constexpr int64_t retire = first + length + delay;
const AirSample west{0.0, -1.5, 0.0, 1.225, 288.15};

TransferClearance certificate() { return {9, 37, 81, birth + 8 * repeat, 2, true}; }

void check_near(double a, double b, double error = 1e-8) { assert(std::abs(a - b) <= error); }

void continuity() {
	TransferDirector pair;
	const auto c = certificate();
	assert(pair.bind(birth, 24, -1, west, c));
	std::array<int64_t, 2> last_sample{{-1, -1}};
	int64_t expected_tick = birth;
	auto sample = [&](double north, double east, double down, int64_t tick) {
		assert(north == 520 && std::abs(east) <= 495.2 && down < -90 && down > -115);
		assert(tick == expected_tick);
		if (tick <= birth + retire) {
			// At the first overlap the tracks are physically on opposite sides.
			const int index = tick >= birth + first && east > 300;
			if (last_sample[index] >= 0)
				assert(tick - last_sample[index] == 12);
			last_sample[index] = tick;
		}
		return west;
	};
	std::set<int> bag{pair.present(0)[0].skin};
	int prior_skin = *bag.begin();
	for (int64_t t = 1; t <= retire + 5 * repeat; ++t) {
		expected_tick = birth + t;
		assert(pair.accept(expected_tick, c, sample));
		const auto slots = pair.present(1.0);
		assert(slots[0].id || slots[1].id);
		if (t < first) {
			assert(slots[0].id == 1 && slots[1].id == 0);
		} else {
			const int64_t pass = (t - first) / repeat;
			const int incoming = (pass + 1) % 2;
			const int lead = 1 - incoming;
			const int64_t since_start = (t - first) % repeat;
			assert(slots[incoming].id == uint64_t(pass + 2));
			if (since_start < length + delay) {
				assert(slots[lead].id == uint64_t(pass + 1));
				const double age = double(since_start) + 1 - delay;
				const double p = std::clamp(age / length, 0.0, 1.0);
				check_near(slots[incoming].pose.coverage, p * p * (3.0 - 2.0 * p), 1e-14);
				check_near(slots[incoming].pose.coverage + slots[lead].pose.coverage, 1, 1e-14);
				check_near(slots[incoming].pose.east, 495.0 - 1.5 * std::max(age, 0.0) / 240);
				check_near(slots[lead].pose.east, -447.0 - 1.5 * age / 240);
			} else {
				assert(slots[lead].id == 0 && slots[incoming].pose.coverage == 1);
			}
			if (since_start == 0) {
				assert(slots[incoming].skin != prior_skin);
				prior_skin = slots[incoming].skin;
				if (pass < 5)
					assert(bag.insert(prior_skin).second);
			}
		}
	}
	assert(bag.size() == 6);
}

// Every refusal compares the incumbent to an independent one-slot run.
enum class Fault { single_draw, late_proof, too_short, cut, spare_revoked, birth_weather };
void refusal(Fault fault) {
	TransferDirector pair;
	Director solo;
	auto c = certificate();
	if (fault == Fault::single_draw || fault == Fault::late_proof)
		c.far_slots = 1;
	if (fault == Fault::too_short)
		c.through_tick = birth + first + repeat + length + delay - 1;
	assert(pair.bind(birth, 11, 3, west, c));
	assert(solo.bind(birth, 11, 3, west, Entry::transfer_lead));
	auto sample = [&](double, double e, double, int64_t t) {
		if (fault == Fault::birth_weather && t == birth + first && e == 495)
			return AirSample{0, 3, 0, 1.225, 288.15};
		return west;
	};
	for (int64_t t = 1; t <= retire; ++t) {
		if (fault == Fault::late_proof && t == first - 1199)
			c.far_slots = 2;
		if (fault == Fault::cut && t == first)
			++c.view;
		if (fault == Fault::cut && t == first + 1)
			--c.view;
		const bool active = pair.accept(birth + t, c, sample);
		assert(active == solo.accept(birth + t, sample));
		if (fault == Fault::spare_revoked && t == first + 1600) {
			assert(pair.present(0.0)[1].pose.coverage > 0);
			c.far_slots = 1;
			assert(pair.accept(birth + t, c, sample)); // paused, same tick
			c.far_slots = 2;
			assert(pair.accept(birth + t, c, sample));
		}
		const auto a = pair.present(0.25);
		if (fault != Fault::spare_revoked || t < first || t >= first + 1600)
			assert(a[1].id == 0);
		assert(a[0].id == uint64_t(active));
		if (!active)
			continue;
		const auto s = solo.present(0.25);
		check_near(a[0].pose.east, s.east);
		assert(a[0].pose.down == s.down && a[0].pose.glow == s.glow);
		if (a[1].id) {
			const auto reduced = pair.present(0.25, -18.0, true);
			const auto daylight = pair.present(0.25, 30.0);
			for (int i = 0; i < 2; ++i) {
				assert(reduced[i].pose.flame == 0 && reduced[i].pose.glow <= 0.32 * a[i].pose.glow + 1e-12);
				check_near(daylight[i].pose.glow, 0.10 * a[i].pose.glow);
			}
		}
		if (fault == Fault::cut && t == first)
			assert(a[0].pose.coverage == 0);
		else
			check_near(a[0].pose.coverage, s.coverage);
	}
}

int main() {
	continuity();
	for (auto fault : {Fault::single_draw, Fault::late_proof, Fault::too_short, Fault::cut, Fault::spare_revoked,
					   Fault::birth_weather})
		refusal(fault);
	TransferDirector pair;
	auto c = certificate();
	assert(!pair.bind(birth, 0, -1, AirSample{0, 3, 0, 1.225, 288.15}, c));
	c.through_tick = birth + retire - 1;
	assert(!pair.bind(birth, 0, -1, west, c));
	c.through_tick++;
	assert(pair.bind(birth, 0, -1, west, c));
	++c.weather;
	assert(!pair.accept(birth, c, [](double, double, double, int64_t) { return west; }));
	assert(pair.present(0)[0].id == 0);
	std::cout << "SC-BAL-02 six handoffs, unique identities, delayed drain and solo refusal checks passed\n";
}
