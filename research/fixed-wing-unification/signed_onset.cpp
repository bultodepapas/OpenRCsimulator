// FWU-03. Isolate the body term by cancelling incidence at each wing station.
// The smoothstep fraction is specified independently of the selector.
#include "nk_aero.hpp"
#include <cstdio>

int main() {
	int checks = 0, failures = 0;
	const double rad = nk::kPi / 180.0;
	for (double negative : {10.0, 12.0, 14.0}) {
		nk::AeroModel model{};
		model.attached_limit = 8 * rad;
		model.a1 = 12 * rad;
		model.n1 = negative * rad;
		model.b1 = 10 * rad;
		model.b2 = 20 * rad;
		model.ys = {-0.5, 0.5};
		model.tail_local_limit = 15 * rad;
		for (double sign : {-1.0, 1.0}) {
			const double onset = sign < 0 ? negative : 12.0;
			for (double x : {0.0, 0.25, 0.5, 0.75, 1.0}) {
				const double angle = sign * (8.0 + x * (onset - 8.0)) * rad;
				model.station_incidence = {-angle, -angle};
				nk::R body[13] = {0, 0, -100, 20 * std::cos(angle), 0, 20 * std::sin(angle), 1};
				nk::R wind[3] = {};
				const auto air = nk::air_compute(body, wind, 1.225);
				const double actual = nk::local_flow_weight(body, air, {}, model, 0.0, {});
				const double expected = x * x * (3.0 - 2.0 * x);
				if (!(std::abs(actual - expected) < 1e-12)) {
					std::fprintf(stderr, "Onset %.1f deg, fraction %.2f, got %.8f expected %.8f\n",
							sign * onset, x, actual, expected);
					++failures;
				}
				++checks;
			}
		}
	}
	std::printf("Native selector: %d samples, %d failures\n", checks, failures);
	return failures != 0;
}
