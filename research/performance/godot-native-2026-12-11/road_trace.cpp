// Standalone diagnostic. Production header result followed by independent wave terms.
// The four reported Windows coordinates lie fully within the first surface.
#include <array>
#include <cmath>
#include <cstdio>
#include <cstring>
#include <limits>
#include "airfield_geometry.hpp"

static void bits(double value) {
	static_assert(std::numeric_limits<double>::is_iec559 && sizeof(double) == 8);
	std::uint64_t raw = 0;
	std::memcpy(&raw, &value, sizeof raw);
	for (unsigned i = 0; i < 8; ++i)
		std::printf("%02x", static_cast<unsigned>((raw >> (8 * i)) & 255u));
}

int main() {
	namespace ag = openrc::airfield_geometry;
	const double inf = std::numeric_limits<double>::infinity();
	const double surfaces[] = {9, 21, -50, 50, 1, 2.5, 4, 32, -80, 80, .9, 5, -inf, inf, -inf, inf, .8, 7.5};
	if (!ag::valid_surface_table(surfaces, 18)) return 1;
	const double terms[][5] = {{.45, 1.2, .8, .6, .17}, {.35, .73, -.35, .9367496998, 2.11},
			{.20, .41, .6, -.8, 4.73}};
	for (double east : {-30., -28.75, -25., -7.5, -3.75}) {
		const auto actual = ag::sample_terrain(20., east, surfaces, 18);
		std::printf("ROAD_TRACE ");
		bits(east);
		for (double lane : actual) bits(lane);
		double h = 0., dn = 0., de = 0., perturbed = 0.;
		for (const auto &term : terms) {
			const double phase = ag::kTau * (term[2] * 20. + term[3] * east) / term[1] + term[4];
			const double s = std::sin(phase), c = std::cos(phase);
			h += term[0] * s;
			const double scale = term[0] * ag::kTau / term[1];
			dn += scale * c * term[2];
			de += scale * c * term[3];
			perturbed += scale * (&term == terms ? std::nextafter(c, -inf) : c) * term[2];
			for (double lane : {phase, s, c, h, dn, de}) bits(lane);
		}
		std::puts("");
		if (actual != std::array<double, 3>{.001 * h, .001 * dn, .001 * de}) return 2;
		if (east == -28.75) {
			std::printf("FIRST_COS_DOWN ");
			bits(.001 * perturbed);
			std::puts("");
		}
	}
}
