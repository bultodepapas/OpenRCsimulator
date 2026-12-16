// SC-FIREFLY-RT. A sparse, deterministic firefly population for presentation only, in render metres
// (x east, y up, z south) and 240 Hz simulation ticks. A pure function of (seed, sites, tick, eye, weather):
// no history, no random source, no allocation per call. Nothing here feeds the simulation.
//
// Behaviour (docs/research/scenery-investigations/SC-FIREFLY-RT/README.md):
// - Photinus-type males patrol a habitat site at walking pace and give a J-stroke flash (a short dip, then a
//   rising climb while lit) every 5.4-6.9 s, skipping some calls.
// - A perched female at a meadow or reed site sometimes answers about 2 s after a male's flash.
// - Every insect signals in bouts: active for part of a 70-240 s cycle and silent for the rest, so the field
//   is quiet most of the time and a few lights appear near and far, as in life.
// - Activity rises after sunset (sun -1 to -4 deg), fades between -10 and -16 deg and leaves a small late-night
//   tail, larger at hedges and tree edges. Wind above about 2.5 m/s and rain suppress it.
// The output lists the lit insects nearest first, so the presenter can give the nearest ones a real light.
#pragma once

#include <algorithm>
#include <array>
#include <cmath>
#include <cstdint>
#include <vector>

namespace openrc::ambient_fireflies {

constexpr double pi = 3.14159265358979323846;
constexpr double hz = 240.0;
constexpr int max_sites = 48;
constexpr int per_site = 4;
constexpr int capacity = 64;
constexpr int row = 6;                      // x, y, z, strength, female (0/1), distance to the eye
constexpr int header = 2;                   // count, activity
constexpr double visible_m = 450.0;         // a flash farther away is below what the display can show
constexpr double reply_delay_s = 2.0;
constexpr double min_period_s = 5.4;
constexpr double max_jitter_s = 0.15;
constexpr double reply_jitter_s = 0.2;
constexpr double reply_width_s = 0.25;
constexpr double min_strength = 0.003;
// Even the latest reply ends before the earliest possible next call.
static_assert(2 * max_jitter_s + reply_delay_s + reply_jitter_s + reply_width_s < min_period_s);

enum Kind : int { meadow = 0, edge = 1, canopy = 2, reeds = 3 };

struct Point {
	double x = 0, y = 0, z = 0;
};
struct Site {
	Point at;           // ground point at the centre of the habitat patch
	double radius = 3;  // horizontal patrol radius, metres
	int kind = meadow;
};
struct Input {
	std::int64_t tick = 0;
	double fraction = 0;          // 0..1 between this tick and the next
	Point eye;
	double sun_elevation_deg = 90;
	Point wind;                   // m/s, render axes
	double rain_mm_h = 0;
	bool reduced_flashes = false; // accessibility: no flashing lights at all
};
struct Frame {
	int count = 0;
	double activity = 0;
	std::array<double, capacity * row> rows{};
};

inline bool finite(const Point &p) { return std::isfinite(p.x) && std::isfinite(p.y) && std::isfinite(p.z); }
inline double smooth(double x) {
	x = std::clamp(x, 0.0, 1.0);
	return x * x * (3.0 - 2.0 * x);
}
inline std::uint64_t mix(std::uint64_t z) {
	z += 0x9e3779b97f4a7c15ULL;
	z = (z ^ (z >> 30)) * 0xbf58476d1ce4e5b9ULL;
	z = (z ^ (z >> 27)) * 0x94d049bb133111ebULL;
	return z ^ (z >> 31);
}
inline std::uint64_t key(std::uint32_t seed, int id, std::int64_t event, unsigned channel) {
	return mix(mix(mix(std::uint64_t(seed) * 0x100000001b3ULL + std::uint64_t(id)) + channel) +
	           static_cast<std::uint64_t>(event));
}
inline double unit(std::uint32_t seed, int id, std::int64_t event, unsigned channel) {
	return double(key(seed, id, event, channel) >> 11) * (1.0 / 9007199254740992.0);
}

// Share of the population signalling, by kind. Dusk rise after sunset, decline through nautical twilight,
// then a late tail (Photuris-like hunters at edges and in tree crowns stay active longest).
inline double activity(double sun_elevation_deg, int kind) {
	if (!std::isfinite(sun_elevation_deg))
		return 0;
	static constexpr std::array<double, 4> tail{0.06, 0.25, 0.30, 0.15};
	const double rise = smooth((-1.0 - sun_elevation_deg) / 3.0);
	const double decline = smooth((-sun_elevation_deg - 10.0) / 6.0);
	return rise * (1.0 - (1.0 - tail[std::clamp(kind, 0, 3)]) * decline);
}
inline double weather(const Input &in) {
	const double wind = std::hypot(in.wind.x, in.wind.z);
	return smooth((4.0 - wind) / 1.5) * smooth(1.0 - in.rain_mm_h / 1.5);
}

// Flash profile on u = time since onset / width: 35 % smooth rise, then a slower fall (photographed flashes).
inline double pulse(double u) {
	if (u <= 0 || u >= 1)
		return 0;
	return u < 0.35 ? smooth(u / 0.35) : 1.0 - smooth((u - 0.35) / 0.65);
}

// Is insect `id` inside a signalling bout at time t (seconds)?
inline bool in_bout(std::uint32_t seed, int id, double t, double share) {
	if (share <= 0)
		return false;
	const double cycle = 70.0 + 170.0 * unit(seed, id, 0, 1);
	const double offset = cycle * unit(seed, id, 0, 2);
	const double active = std::clamp((0.25 + 0.35 * unit(seed, id, 0, 3)) * share, 0.0, 1.0) * cycle;
	const double shifted = t + offset;
	const auto c = static_cast<std::int64_t>(std::floor(shifted / cycle));
	const double local = shifted - double(c) * cycle;
	const double start = (cycle - active) * unit(seed, id, c, 4);
	return local >= start && local < start + active;
}

struct Flash {
	double onset = 0, width = 0, gain = 0;
	bool valid = false;
};
// The male call whose window may contain t: call k = floor((t - phase) / period), with onset jitter and skips.
inline Flash male_call(std::uint32_t seed, int id, double t, std::int64_t shift = 0) {
	const double period = min_period_s + 1.5 * unit(seed, id, 0, 5);
	const double phase = period * unit(seed, id, 0, 6);
	const std::int64_t k = static_cast<std::int64_t>(std::floor((t - phase) / period)) + shift;
	Flash f;
	f.onset = phase + double(k) * period + 2 * max_jitter_s * (unit(seed, id, k, 7) - 0.5);
	f.width = 0.30 + 0.20 * unit(seed, id, 0, 8);
	f.gain = 0.7 + 0.3 * unit(seed, id, k, 9);
	f.valid = unit(seed, id, k, 10) >= 0.15; // about one call in seven is skipped
	return f;
}

// Patrol position of a flying male: slow incommensurate loops inside the site at walking pace,
// a J-stroke around each flash, and a small drift downwind.
inline Point flyer(std::uint32_t seed, int id, const Site &site, double t, const Flash &f, const Point &wind) {
	const double r = std::max(site.radius, 0.5);
	const double speed = 0.35 + 0.35 * unit(seed, id, 0, 11); // m/s along the loop
	const double w1 = speed / r, w2 = 1.618 * w1, w3 = 0.877 * w1, w4 = 1.411 * w1;
	const double p = 2 * pi * unit(seed, id, 0, 12), q = 2 * pi * unit(seed, id, 0, 13);
	// Each axis spans at most r / sqrt(2), so the loop never leaves the patrol disc.
	const double a = r * 0.70710678118654752;
	const double dx = a * (0.62 * std::sin(w1 * t + p) + 0.38 * std::sin(w2 * t + q));
	const double dz = a * (0.62 * std::cos(w3 * t + q) + 0.38 * std::cos(w4 * t + p));
	static constexpr std::array<double, 4> base{0.45, 0.9, 2.2, 0.55};
	static constexpr std::array<double, 4> span{0.5, 1.6, 2.4, 0.5};
	const int kind = std::clamp(site.kind, 0, 3);
	double y = base[kind] + span[kind] * unit(seed, id, 0, 14) + 0.12 * std::sin(0.7 * t + q);
	const double local = t - f.onset;
	if (local > -0.35 && local < f.width + 1.2)
		y += -0.09 * smooth((local + 0.32) / 0.32) + 0.37 * smooth(local / f.width) -
		     0.28 * smooth((local - f.width) / 1.18);
	return {site.at.x + dx + 0.15 * std::tanh(0.5 * wind.x), site.at.y + y,
	        site.at.z + dz + 0.15 * std::tanh(0.5 * wind.z)};
}

struct Lit {
	Point at;
	double strength = 0, female = 0, distance = 0;
};

inline void emit(std::vector<Lit> &lit, const Point &at, double strength, bool female, const Point &eye) {
	if (strength <= min_strength)
		return;
	const double d = std::hypot(at.x - eye.x, at.y - eye.y, at.z - eye.z);
	if (d <= visible_m)
		lit.push_back({at, strength, female ? 1.0 : 0.0, d});
}

class Population {
	std::uint32_t seed_ = 0;
	std::vector<Site> sites_;
	std::vector<Lit> lit_;

public:
	// Sites must be finite, with 0.5 <= radius <= 12 m and a known kind; at most max_sites.
	bool configure(std::uint32_t seed, const std::vector<Site> &sites) {
		if (sites.size() > std::size_t(max_sites))
			return false;
		for (const Site &s : sites)
			if (!finite(s.at) || !(s.radius >= 0.5 && s.radius <= 12.0) || s.kind < meadow || s.kind > reeds)
				return false;
		seed_ = seed;
		sites_ = sites;
		lit_.reserve(std::size_t(max_sites) * per_site * 2);
		return true;
	}
	std::size_t sites() const { return sites_.size(); }

	Frame evaluate(const Input &in) {
		Frame out;
		lit_.clear();
		if (in.reduced_flashes || !finite(in.eye) || !finite(in.wind) || !std::isfinite(in.fraction) ||
		    !(in.rain_mm_h >= 0) || !std::isfinite(in.rain_mm_h))
			return out;
		const double t = (double(in.tick) + std::clamp(in.fraction, 0.0, 1.0)) / hz;
		const double calm = weather(in);
		double total = 0;
		for (std::size_t s = 0; s < sites_.size(); ++s) {
			const Site &site = sites_[s];
			const double share = activity(in.sun_elevation_deg, site.kind) * calm;
			total += share;
			if (share <= 0)
				continue;
			const int base = int(s) * per_site;
			const int residents = 1 + int(key(seed_, base, 0, 0) % per_site);
			const bool perch = site.kind == meadow || site.kind == reeds;
			const Point female_at{site.at.x + 0.6 * (unit(seed_, base, 0, 15) - 0.5) * site.radius,
			                      site.at.y + (site.kind == reeds ? 0.45 : 0.22) + 0.15 * unit(seed_, base, 0, 16),
			                      site.at.z + 0.6 * (unit(seed_, base, 0, 17) - 0.5) * site.radius};
			for (int j = perch ? 1 : 0; j < residents; ++j) {
				const int id = base + j;
				// Search as far ahead as jitter can advance the next onset.
				// Pulse and reply ages still use the actual observation time.
				const Flash f = male_call(seed_, id, t + max_jitter_s);
				if (!f.valid || !in_bout(seed_, id, f.onset, share))
					continue;
				const double strength = f.gain * pulse((t - f.onset) / f.width);
				if (strength > min_strength)
					emit(lit_, flyer(seed_, id, site, t, f, in.wind), strength, false, in.eye);
				if (perch) {
					const auto call = static_cast<std::int64_t>(std::floor(f.onset * 4.0));
					if (unit(seed_, id, call, 18) < 0.35) {
						const double onset = f.onset + reply_delay_s + reply_jitter_s * unit(seed_, id, call, 19);
						emit(lit_, female_at, 0.6 * pulse((t - onset) / reply_width_s), true, in.eye);
					}
				}
			}
		}
		out.activity = sites_.empty() ? 0.0 : total / double(sites_.size());
		std::sort(lit_.begin(), lit_.end(), [](const Lit &a, const Lit &b) {
			return a.distance != b.distance ? a.distance < b.distance : a.at.x < b.at.x;
		});
		const int n = std::min<int>(int(lit_.size()), capacity);
		for (int i = 0; i < n; ++i) {
			const Lit &l = lit_[std::size_t(i)];
			double *r = &out.rows[std::size_t(i) * row];
			r[0] = l.at.x;
			r[1] = l.at.y;
			r[2] = l.at.z;
			r[3] = l.strength;
			r[4] = l.female;
			r[5] = l.distance;
		}
		out.count = n;
		return out;
	}
};

} // namespace openrc::ambient_fireflies
