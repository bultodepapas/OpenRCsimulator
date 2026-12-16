// SC-FIREFLY-RT regression for src/ambient_fireflies.hpp. Prints a stable summary (compared under sanitizers).
#include "src/ambient_fireflies.hpp"
#include <cassert>
#include <cstdio>
using namespace openrc::ambient_fireflies;

static std::vector<Site> club() {
	std::vector<Site> s;
	// Two near meadow pockets, a hedge, tree edges at 60-300 m, reeds by a lake.
	s.push_back({{-22., 0., 8.}, 2.5, meadow});
	s.push_back({{23., 0., 7.}, 2.5, meadow});
	s.push_back({{-60., 0., -40.}, 6., edge});
	s.push_back({{80., 0., -90.}, 6., edge});
	s.push_back({{150., 2., -200.}, 8., canopy});
	s.push_back({{-260., 1., -120.}, 8., canopy});
	s.push_back({{300., 0., 150.}, 5., reeds});
	s.push_back({{40., 0., 60.}, 4., meadow});
	return s;
}
static Input dusk(std::int64_t tick) {
	Input in;
	in.tick = tick;
	in.eye = {0., 1.7, 0.};
	in.sun_elevation_deg = -6.;
	in.wind = {0.6, 0., 0.};
	return in;
}

// Seed 2063 has one resident here. Its call starts before the nominal
// period boundary, including at the audit's fractional-tick witness.
static void early_onset() {
	Population p;
	assert(p.configure(2063, {{{10., 0., 10.}, 2.5, edge}}));
	Input in = dusk(32896);
	in.fraction = 0.25;
	const auto early = p.evaluate(in);
	assert(early.count == 1 && std::abs(early.rows[3] - 0.122674628400) < 1e-10);
	in.reduced_flashes = true;
	assert(p.evaluate(in).count == 0);
	const Flash event = male_call(2063, 0, 32896.25 / hz, 1);
	assert(event.valid && in_bout(2063, 0, event.onset, 1.0));
	// Span onset, nominal boundary, fall and extinction at both fixed and interpolated times.
	for (int tick = 32880; tick <= 33020; ++tick) {
		for (double fraction : {0.0, 0.25, 0.75, 1.0}) {
			in = dusk(tick);
			in.fraction = fraction;
			const double t = (tick + fraction) / hz;
			const double expected = event.gain * pulse((t - event.onset) / event.width);
			const auto frame = p.evaluate(in);
			assert(frame.count == (expected > min_strength ? 1 : 0));
			if (frame.count)
				assert(frame.rows[3] == expected && frame.rows[4] == 0.0);
		}
	}
}

int main() {
	early_onset();
	Population p;
	assert(p.configure(7, club()));
	assert(!p.configure(7, {{{0, 0, 0}, 0.1, meadow}}));      // radius too small
	assert(!p.configure(7, {{{0, NAN, 0}, 2.0, meadow}}));    // not finite
	assert(!p.configure(7, std::vector<Site>(max_sites + 1))); // too many sites
	assert(p.configure(7, club()));

	// Deterministic: the same tick gives the same frame.
	const Frame a = p.evaluate(dusk(100000)), b = p.evaluate(dusk(100000));
	assert(a.count == b.count && a.rows == b.rows);

	// No fireflies in daylight, with reduced flashes, in a gale or in rain.
	Input day = dusk(100000);
	day.sun_elevation_deg = 20.;
	assert(p.evaluate(day).count == 0);
	Input reduced = dusk(100000);
	reduced.reduced_flashes = true;
	assert(p.evaluate(reduced).count == 0);
	Input gale = dusk(100000);
	gale.wind = {6., 0., 0.};
	assert(p.evaluate(gale).count == 0);
	Input rain = dusk(100000);
	rain.rain_mm_h = 3.;
	assert(p.evaluate(rain).count == 0);

	// Ten minutes of dusk at 30 Hz presentation: sparse, never over capacity, nearest first, plausible heights,
	// near and far lights both occur, females answer about 2 s after a male in their site.
	int frames = 0, lit_frames = 0, total = 0, near = 0, far = 0, females = 0, peak = 0;
	for (std::int64_t tick = 0; tick < 240 * 600; tick += 8) {
		const Frame f = p.evaluate(dusk(tick));
		++frames;
		assert(f.count >= 0 && f.count <= capacity);
		lit_frames += f.count > 0;
		total += f.count;
		peak = std::max(peak, f.count);
		for (int i = 0; i < f.count; ++i) {
			const double *r = &f.rows[std::size_t(i) * row];
			if (i > 0)
				assert(r[5] >= f.rows[std::size_t(i - 1) * row + 5]);
			assert(r[3] > 0. && r[3] <= 1.0);
			// Height above the nearest site's ground and horizontal reach within its patrol radius plus drift.
			const auto sites = club();
			std::size_t best = 0;
			double best_d = 1e30;
			for (std::size_t s = 0; s < sites.size(); ++s) {
				const double d = std::hypot(r[0] - sites[s].at.x, r[2] - sites[s].at.z);
				if (d < best_d) {
					best_d = d;
					best = s;
				}
			}
			const double ground = r[1] - sites[best].at.y;
			assert(ground > 0.1 && ground < 5.5);
			assert(best_d <= sites[best].radius * 1.01 + 0.2);
			near += r[5] < 40.;
			far += r[5] > 120.;
			females += r[4] > 0.5;
		}
	}
	const double mean = double(total) / frames;
	std::printf("dusk: frames=%d lit_share=%.3f mean_lit=%.3f peak=%d near=%d far=%d female=%d\n", frames,
	            double(lit_frames) / frames, mean, peak, near, far, females);
	assert(mean > 0.05 && mean < 3.0); // sparse: a few lights at once, often none
	assert(peak <= 8);
	assert(near > 0 && far > 0 && females > 0);

	// Deep night keeps only a thin tail; edges and canopies dominate it.
	int night_total = 0, night_edge = 0;
	for (std::int64_t tick = 0; tick < 240 * 600; tick += 8) {
		Input in = dusk(tick);
		in.sun_elevation_deg = -30.;
		const Frame f = p.evaluate(in);
		night_total += f.count;
		for (int i = 0; i < f.count; ++i)
			night_edge += f.rows[std::size_t(i) * row + 5] > 50.;
	}
	std::printf("night: total=%d edge_share=%.3f activity=%.3f\n", night_total,
	            night_total ? double(night_edge) / night_total : 0.0, p.evaluate(dusk(0)).activity);
	assert(night_total < total);
	assert(activity(-30., meadow) < activity(-30., edge));
	assert(activity(0., edge) == 0. && activity(-5., meadow) > 0.9);
	std::printf("ok\n");
	return 0;
}
