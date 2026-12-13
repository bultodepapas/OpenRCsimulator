// SC-FIREFLY-RT evaluation aid: given the habitat sites a flight printed (`--fireflies-sites`), find simulation times
// and pilot azimuths at which the real population shows several flashes in view, one of them near. Captures are then
// taken at exactly those instants, so the pictures show what the game shows then, not a staged scene.
// Build: g++ -std=c++17 -O2 -Iresearch/native-kernel/src research/scenery/fireflies/find_views.cpp -o find_views
// Usage: find_views <sun_elevation_deg> <wind_mps> < sites.txt   (sites.txt: the numbers of the printed array)
#include "ambient_fireflies.hpp"
#include <cstdio>
#include <iostream>
#include <vector>

using namespace openrc::ambient_fireflies;

int main(int argc, char **argv) {
	if (argc < 3)
		return 2;
	const double elevation = std::atof(argv[1]), wind = std::atof(argv[2]);
	std::vector<double> v;
	for (double x; std::cin >> x;)
		v.push_back(x);
	std::vector<Site> sites;
	for (std::size_t i = 0; i + 4 < v.size(); i += 5)
		sites.push_back({{v[i], v[i + 1], v[i + 2]}, v[i + 3], int(v[i + 4])});
	Population p;
	if (!p.configure(2063, sites)) {
		std::fprintf(stderr, "configure refused\n");
		return 1;
	}
	struct Best {
		double score = -1, t = 0, az = 0;
		int in_view = 0;
		double nearest = 0;
	};
	std::vector<Best> best;
	// Render axes: x east, z south; pilot azimuth 0 looks north (-z), 90 east (+x). Horizontal half-FOV 35 deg.
	for (std::int64_t tick = 240 * 2; tick < 240 * 90; tick += 2) {
		Input in;
		in.tick = tick;
		in.eye = {0, 1.7, 0};
		in.sun_elevation_deg = elevation;
		in.wind = {wind, 0, 0};
		const Frame f = p.evaluate(in);
		if (f.count < 2)
			continue;
		for (int az = 0; az < 360; az += 10) {
			const double a = az * pi / 180.0;
			const double fx = std::sin(a), fz = -std::cos(a);
			int count = 0;
			double nearest = 1e9;
			for (int i = 0; i < f.count; ++i) {
				const double *r = &f.rows[std::size_t(i) * row];
				const double dx = r[0], dz = r[2], d = std::hypot(dx, dz);
				const double c = (dx * fx + dz * fz) / std::max(d, 1e-6);
				if (c < std::cos(35.0 * pi / 180.0) || r[3] < 0.3)
					continue;
				++count;
				nearest = std::min(nearest, r[5]);
			}
			if (count < 2)
				continue;
			const double score = count + (nearest < 25 ? 2.0 : 0.0);
			best.push_back({score, tick / 240.0, double(az), count, nearest});
		}
	}
	std::sort(best.begin(), best.end(), [](const Best &a, const Best &b) { return a.score > b.score; });
	for (std::size_t i = 0; i < std::min<std::size_t>(best.size(), 12); ++i)
		std::printf("t=%.3f az=%.0f in_view=%d nearest=%.1f\n", best[i].t, best[i].az, best[i].in_view,
		            best[i].nearest);
	return 0;
}
