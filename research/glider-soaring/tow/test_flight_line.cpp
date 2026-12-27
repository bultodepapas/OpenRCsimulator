// SG-08/10. Configurable flight-line force, rotational work and input rejection.
#include "flight_line.hpp"

#include <cstdlib>
#include <iostream>
#include <limits>

#define CHECK(test) do { if (!(test)) { std::cerr << __LINE__ << " failed " #test "\n"; std::exit(1); } } while (false)

int main() {
	using namespace tow;
	// Equal translational speed. All extension work comes from rotation of the two
	// offset hooks. The forward relative speed is 2 - 0.5 m/s at this instant.
	std::array<R, 13> t{21, -1, -80, 13, 0, 0, 1, 0, 0, 0, 0, 0, -2};
	std::array<R, 13> g{0, 0, -81, 13, 0, 0, 1, 0, 0, 0, 0, 0.5, 0};
	const Vec a{0, 1, 0}, b{0, 0, 1};
	Line line;
	auto solve = [&](bool attached, R length = 20, R k = 30, R c = 2) {
		return evaluate_line(t.data(), g.data(), a, b, length, k, c, attached, line);
	};
	CHECK(solve(true));
	CHECK((line.hooks[tug].position == Vec{21, 0, -80}));
	CHECK((line.hooks[glider].position == Vec{0, 0, -80}));
	CHECK(line.distance == 21 && line.rate == 1.5 && line.stored == 15 && line.tension == 33);
	CHECK((line.loads[tug] == Loads{-33, 0, 0, 0, 0, 33}));
	CHECK((line.loads[glider] == Loads{33, 0, 0, 0, 33, 0}));
	const R power = t[12] * line.loads[tug][5] + g[11] * line.loads[glider][4];
	CHECK(power == -49.5); // −45 W spring work and −4.5 W damping.

	// Clear all loads on release or slack, retain geometric observations.
	CHECK(solve(false));
	CHECK(line.distance == 21 && line.rate == 1.5 && line.stored == 0 && line.tension == 0);
	CHECK(line.loads[tug] == Loads{} && line.loads[glider] == Loads{});
	CHECK(solve(true, 21) && line.tension == 0 && line.stored == 0);
	CHECK(solve(true, 22) && line.tension == 0);
	t[12] = 20;
	CHECK(solve(true) && line.tension == 0 && line.stored == 15);
	t[0] = 0;
	CHECK(solve(true) && line.distance == 0 && line.rate == 0 && line.tension == 0);

	// Malformed coefficients remain invalid even if a slack or disconnected state
	// would not use them. Neither trial attitude may be degenerate.
	constexpr double inf = std::numeric_limits<double>::infinity();
	CHECK(!solve(false, 0) && !solve(true, -1) && !solve(true, inf));
	CHECK(!solve(true, 20, -1) && !solve(false, 20, inf));
	CHECK(!solve(true, 20, 30, -1) && !solve(false, 20, 30, inf));
	CHECK(!evaluate_line(t.data(), g.data(), {0, inf, 0}, b, 20, 30, 2, true, line));
	t[6] = 0;
	CHECK(!solve(true));
	t[6] = 1;
	g[6] = 0;
	CHECK(!solve(false));
	g[6] = 1;
	t[0] = inf;
	CHECK(!solve(true));
	std::cout << "Flight line checks passed\n";
}
