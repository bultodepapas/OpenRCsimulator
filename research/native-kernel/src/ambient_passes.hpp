#pragma once

// SC-JET / SC-FLYBY / SC-SKY-N. All positions here use presentation axes
// (east, up, south). No simulation, rendering or audio device dependencies.
#include <algorithm>
#include <array>
#include <cmath>
#include <cstdint>
#include <limits>

namespace ambient_passes {
using Tick = std::int64_t;
using Key = std::uint64_t;
using Vec = std::array<double, 3>;
constexpr double pi = 3.14159265358979323846;
constexpr Tick hz = 240;
constexpr double cruise_speed = 231.5;
constexpr double cruise_height = 10668.0;
constexpr double ice_birth = 34.1 / cruise_speed;
enum Fixture { natural, eastbound, westbound, old_ice, blackbird, shooting_star, saucer };

struct Input {
	Key seed = 0;
	Tick tick = 0;
	double fraction = 0.0;
	Fixture fixture = natural;
	bool traffic = false, meteors = false;
	bool clear = false, reduced_flashes = true, history = false;
	int grants = 0; // total draws available for passes in this view
	double sun_deg = 45.0, moon = 0.0;
	Vec eye{0, 1.7, 0}, forward{0, 0, -1}, right{1, 0, 0}, up{0, 1, 0};
	double near_m = 1.0, far_m = 21000.0, vfov_deg = 50.0, aspect = 16. / 9.;
	int pixel_height = 1080;
	double wind_e = 0.0, wind_n = 0.0; // frozen on entry
	// The host qualifies a fixed, attached listener on the surveyed route.
	// Eligibility follows the acoustic listener independently of the view frustum.
	bool witness = false, sound_allowed = false;
	Vec listener{0, 1.7, 0};
	double sound_speed = 340.29228686527705;
};

// Header layout shared with passes.gd. The clipped strip needs at most five triangles.
// The renderer collapses unused triangles in its fixed list of eighteen vertices.
// Ice entries contain world XYZ, age * k, depth-cap factor k and signed transverse metres * k.
constexpr int ice_offset = 36, stride = 6, max_vertices = 18;
using Frame = std::array<double, ice_offset + max_vertices * stride>;
struct Route {
	Vec center{}, ground{}, air{};
	double life = 0.0, gap = 0.0;
	bool broken = false;
};
struct BlackbirdRoute {
	Vec center{}, heading{};
	double bank = 0.;
};
struct State {
	Key seed = 0;
	Tick slot = -1, last_tick = -1;
	double last_frac = 0.0, white = 0.0, red = 0.0, last_sun = 90.0;
	Route route{};
	BlackbirdRoute blackbird_route{};
	bool initialized = false, witnessed = false, paid = false;
	int credit = 0, arrival_tick = -1;
	Tick dark_ticks = 0, meteor_due = 0, meteor_id = 0, meteor_start = -1;
	Vec listener{};
	double sound_speed = 0.;
};

inline Vec add(Vec a, Vec b) { return {a[0] + b[0], a[1] + b[1], a[2] + b[2]}; }
inline Vec mul(Vec v, double x) { return {v[0] * x, v[1] * x, v[2] * x}; }
inline Vec sub(Vec a, Vec b) { return add(a, mul(b, -1.0)); }
inline double dot(Vec a, Vec b) { return a[0] * b[0] + a[1] * b[1] + a[2] * b[2]; }
inline Vec cross(Vec a, Vec b) {
	return {a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]};
}
inline Vec unit(Vec v) {
	const double length = std::sqrt(dot(v, v));
	return length > 1.e-9 ? mul(v, 1.0 / length) : Vec{};
}
inline double ramp(double lo, double hi, double x) {
	const double f = std::clamp((x - lo) / (hi - lo), 0.0, 1.0);
	return f * f * (3.0 - 2.0 * f);
}
inline Key mix(Key x) {
	x = (x ^ (x >> 30)) * UINT64_C(0xbf58476d1ce4e5b9);
	x = (x ^ (x >> 27)) * UINT64_C(0x94d049bb133111eb);
	return x ^ (x >> 31);
}
inline double draw(Key seed, Key slot, Key purpose) {
	const Key key = mix(seed + UINT64_C(0x53434a4554000001)) ^ mix(slot + 0x46c1);
	return static_cast<double>(mix(key + purpose * UINT64_C(0x9e3779b97f4a7c15)) >> 11) * 0x1.0p-53;
}
inline int center(Key seed, Tick slot) { return 120 + int(121 * draw(seed, slot, 1)); }
inline Route route(const Input &in, Tick slot) {
	double az = 2 * pi * draw(in.seed, slot, 5);
	const double offset_draw = draw(in.seed, slot, 4);
	const double distance = draw(in.seed, slot, 3);
	double offset = (offset_draw < .70 ? 22000. + 7000. * distance : 5000. + 8000. * distance) *
	                (draw(in.seed, slot, 7) < .5 ? -1.0 : 1.0);
	double profile = draw(in.seed, slot, 2);
	if (in.fixture != natural) {
		az = in.fixture == old_ice ? pi : (in.fixture == westbound ? -pi / 2 : pi / 2);
		offset = in.fixture == westbound ? -24000. : in.fixture == old_ice ? 5000. : 24000.;
		profile = 1.0;
	}
	const Vec along{std::sin(az), 0, -std::cos(az)};
	const Vec across{-std::cos(az), 0, -std::sin(az)};
	const Vec wind{in.wind_e, 0, -in.wind_n};
	const double component = dot(wind, across);
	const Vec ground =
	    mul(along, dot(wind, along) + std::sqrt(cruise_speed * cruise_speed - component * component));
	return {add(mul(across, offset), {0, cruise_height, 0}),
	        ground,
	        sub(ground, wind),
	        profile < .40   ? 0.
	        : profile < .60 ? 12.
	                        : 90.,
	        60. * draw(in.seed, slot, 6) - 30.,
	        profile >= .60 && profile < .85};
}
inline bool finite(Vec v) { return std::isfinite(v[0]) && std::isfinite(v[1]) && std::isfinite(v[2]); }
inline bool valid(const Input &in) {
	return in.tick >= 0 && in.tick <= std::numeric_limits<Tick>::max() - 2 * hz * 600 && in.fraction >= 0 &&
	       in.fraction <= 1 && in.pixel_height > 0 && in.aspect > 0 && std::isfinite(in.aspect) &&
	       in.vfov_deg >= 1 && in.vfov_deg <= 120 && in.near_m > 0 && in.near_m < 100 && in.far_m >= 21000 &&
	       std::isfinite(in.far_m) && finite(in.eye) && finite(in.forward) && finite(in.right) && finite(in.up) &&
	       std::abs(dot(in.forward, in.forward) - 1) < .001 && std::abs(dot(in.right, in.right) - 1) < .001 &&
	       dot(cross(in.right, in.forward), in.up) > .999 && std::abs(dot(in.up, in.up) - 1) < .001 &&
	       std::hypot(in.wind_e, in.wind_n) <= 50.000000001 && in.sun_deg >= -90 && in.sun_deg <= 90 &&
	       in.moon >= 0 && in.moon <= 1;
}
inline void put(Frame &f, int at, Vec v) { std::copy(v.begin(), v.end(), f.begin() + at); }
inline bool visible(const Input &in, Vec center_point, double radius) {
	const Vec d = sub(center_point, in.eye);
	const double z = dot(d, in.forward);
	const double t = std::tan(in.vfov_deg * pi / 360), tx = t * in.aspect;
	return z + radius >= in.near_m && std::abs(dot(d, in.right)) <= z * tx + radius * std::hypot(1., tx) &&
	       std::abs(dot(d, in.up)) <= z * t + radius * std::hypot(1., t);
}

struct Vertex {
	Vec p;
	double depth, age, transverse;
};
struct Poly {
	std::array<Vertex, 8> v{};
	int size = 0;
};
inline Poly clip(const Poly &src, double plane, bool beyond) {
	Poly out;
	if (src.size == 0)
		return out;
	Vertex a = src.v[src.size - 1];
	for (int i = 0; i < src.size; ++i) {
		const Vertex b = src.v[i];
		const bool inside_a = beyond ? a.depth >= plane : a.depth <= plane;
		const bool inside_b = beyond ? b.depth >= plane : b.depth <= plane;
		if (inside_a != inside_b && a.depth != plane && b.depth != plane) {
			const double t = (plane - a.depth) / (b.depth - a.depth);
			out.v[out.size++] = {add(a.p, mul(sub(b.p, a.p), t)), plane, a.age + t * (b.age - a.age),
			                     a.transverse + t * (b.transverse - a.transverse)};
		}
		if (inside_b)
			out.v[out.size++] = b;
		a = b;
	}
	return out;
}
inline void triangles(const Poly &poly, const Input &in, Frame &f, int &count) {
	for (int i = 1; i + 1 < poly.size && count + 3 <= max_vertices; ++i) {
		for (int index : {0, i, i + 1}) {
			const Vertex &v = poly.v[index];
			const double k = std::min(1., 20500. / v.depth);
			const int at = ice_offset + stride * count++;
			put(f, at, add(in.eye, mul(sub(v.p, in.eye), k)));
			f[at + 3] = v.age * k;
			f[at + 4] = k;
			f[at + 5] = v.transverse * k;
		}
	}
}
inline void ice(const Input &in, const Route &r, Vec nose, double t, Frame &f) {
	const double lo = std::max(ice_birth, t - 180.);
	const double hi = std::min(r.life, t + 180.);
	if (lo >= hi || (r.broken && t - hi >= r.gap - 6. && t - lo <= r.gap + 6.))
		return;
	const Vec axis = unit(cross(sub(nose, in.eye), r.air));
	if (dot(axis, axis) < .99)
		return;
	const Vec young = sub(nose, mul(r.air, lo)), old = sub(nose, mul(r.air, hi));
	const double radius = cruise_speed * (hi - lo) * .5 + (7. + .58 * hi) * .5;
	if (!visible(in, mul(add(young, old), .5), radius))
		return;
	Poly strip;
	for (int i = 0; i < 4; ++i) {
		const double age = i < 2 ? lo : hi;
		const Vec spine = i < 2 ? young : old;
		const double depth = dot(sub(spine, in.eye), in.forward);
		const double metres_per_pixel =
		    std::max(in.near_m, depth) * 2. * std::tan(in.vfov_deg * pi / 360.) / in.pixel_height;
		const double lateral = (i == 0 || i == 3 ? -1. : 1.) * ((7. + .58 * age) * .5 + 1.5 * metres_per_pixel);
		const Vec p = add(spine, mul(axis, lateral));
		strip.v[strip.size++] = {p, dot(sub(p, in.eye), in.forward), age, lateral};
	}
	const Poly front = clip(strip, in.near_m, true);
	int count = 0;
	triangles(clip(front, 20500., false), in, f, count);
	// A coplanar quad is owned exclusively by the near portion.
	bool beyond = false;
	for (int i = 0; i < front.size; ++i)
		beyond |= front.v[i].depth > 20500.;
	if (beyond)
		triangles(clip(front, 20500., true), in, f, count);
	f[1] = count;
	f[14] = t;
	f[15] = r.life;
	f[16] = r.broken ? r.gap : -1000.;
	const double dip = std::acos(6371000. / (6371000. + cruise_height)) * 180. / pi;
	f[17] = ramp(-.5, .5, in.sun_deg + dip);
}
inline double pulse_integral(double t, double lo, double hi) {
	const double whole = std::floor(t / hz);
	return whole * (hi - lo) + std::clamp(t - whole * hz - lo, 0., hi - lo);
}
inline double exposure(double t, double dt, double lo, double hi) {
	return (pulse_integral(t, lo, hi) - pulse_integral(t - dt, lo, hi)) / dt;
}
inline void jet(State &s, const Input &in, double dt, bool continuous, Frame &f) {
	Tick slot = in.tick / (600 * hz);
	const int local = int(in.tick % (600 * hz));
	double t = 0;
	if (in.fixture == natural) {
		int delta = local - center(in.seed, slot) * hz;
		if (delta >= 270 * hz) {
			++slot;
			delta = local - (600 + center(in.seed, slot)) * hz;
		}
		if (delta < -180 * hz || delta >= 270 * hz) {
			s.white = 0;
			s.red = 0;
			return;
		}
		t = (delta + in.fraction) / hz;
	} else {
		t = (in.tick + in.fraction) / hz;
		if (t >= 270.)
			return;
	}
	if (s.slot != slot) {
		s.slot = slot;
		s.route = route(in, slot);
		continuous = false;
	}
	const Route &r = s.route;
	const Vec nose = add(r.center, mul(r.ground, t));
	const bool body = std::abs(t) < 180. && visible(in, nose, 28.);
	if (in.reduced_flashes || !continuous) {
		s.white = 0;
		s.red = 0;
	} else if (dt > 0) {
		const double phase = double(in.tick % hz) + in.fraction;
		s.white = exposure(phase, dt, 0., 14.4) + exposure(phase, dt, 38.4, 52.8);
		s.red = exposure(phase, dt, 120., 139.2);
	}
	if (body) {
		const double z = dot(sub(nose, in.eye), in.forward);
		const double k = std::min(1., 20500. / std::max(in.near_m, z));
		f[0] = 1;
		put(f, 3, add(in.eye, mul(sub(nose, in.eye), k)));
		put(f, 6, unit(r.air));
		f[9] = 1. - ramp(150, 180, std::abs(t));
		f[11] = s.white;
		f[12] = s.red;
		f[13] = k;
	}
	if (in.grants > int(body))
		ice(in, r, nose, t, f);
}

inline Tick meteor_interval(Key key, Tick ordinal) {
	const double seconds = 60. * (8. + 14. * draw(key, ordinal, 40));
	const double fraction = ordinal == 0 ? draw(key, ordinal, 41) : 1.;
	return std::max<Tick>(1, std::llround(hz * seconds * fraction));
}
inline void meteor(State &s, const Input &in, bool continuous, Frame &f) {
	constexpr double end = 174.;
	const bool forced = in.fixture == shooting_star;
	if (!forced && (!in.meteors || in.fixture != natural))
		return;
	if (s.meteor_due == 0)
		s.meteor_due = meteor_interval(in.seed, 0);
	const Tick step = s.last_tick < 0 ? 0 : in.tick - s.last_tick;
	if (!continuous || in.reduced_flashes || in.sun_deg >= -6.)
		s.meteor_start = -1;
	if (!forced && continuous && in.sun_deg <= -12. && s.last_sun <= -12.) {
		// Never infer darkness at an earlier deadline from a later sky edit.
		s.dark_ticks += step;
		if (s.dark_ticks >= s.meteor_due) {
			s.meteor_start = in.tick - (s.dark_ticks - s.meteor_due);
			s.meteor_due += meteor_interval(in.seed, ++s.meteor_id);
		}
	}
	if (forced && in.sun_deg <= -12.)
		s.meteor_start = 0;
	if (s.meteor_start < 0)
		return;
	const double age = double(in.tick - s.meteor_start) + in.fraction;
	if (age < 0 || age >= end || in.reduced_flashes || !in.clear || in.sun_deg >= -6. ||
	    in.grants <= int(f[0] > 0) + int(f[1] > 0)) {
		s.meteor_start = -1;
		return;
	}
	const double az = forced ? -.14 : (draw(in.seed, s.meteor_id, 42) - .5) * 1.9;
	const double el = forced ? .37 : .38 + draw(in.seed, s.meteor_id, 43) * .42;
	const double side = forced || draw(in.seed, s.meteor_id, 44) < .5 ? 1. : -1.;
	const Vec origin{std::sin(az) * std::cos(el), std::sin(el), -std::cos(az) * std::cos(el)};
	const Vec tangent =
	    unit(add(mul({std::cos(az), 0, std::sin(az)}, side),
	             mul({-std::sin(az) * std::sin(el), std::cos(el), std::cos(az) * std::sin(el)}, -.48)));
	if (!visible(in, add(in.eye, mul(origin, 19000.)), 4200.))
		return;
	f[2] = 1.;
	put(f, 18, origin);
	put(f, 21, tangent);
	f[24] = age;
	f[25] = ramp(-6., -12., in.sun_deg);
}
// The visible flight segment and its 19 m hull fit the surveyed 800 m Club disk.
constexpr Tick pass_center_tick = 12 * hz, pass_half_ticks = 384;
constexpr int pass_first_tick = int(pass_center_tick - pass_half_ticks);
constexpr int pass_end_tick = int(pass_center_tick + pass_half_ticks);
constexpr double pass_speed = 410., pass_half_time = double(pass_half_ticks) / hz;
inline BlackbirdRoute blackbird_route(Key seed) {
	constexpr double bank = 21. * pi / 180.;
	if (seed == 1) {
		const double sign = draw(seed, 0, 70) < .5 ? -1. : 1.;
		return {{0., 115., -380.}, {sign, 0., 0.}, -sign * bank};
	}
	const double az = 2. * pi * draw(seed, 0, 71);
	const Vec heading{std::sin(az), 0., -std::cos(az)};
	// The upper two bits select level north, climb, descent or level south.
	// Keep the original level routes and their random channels reproducible.
	const unsigned profile = uint32_t(seed) >> 30;
	double side = heading[0] >= 0. ? 1. : -1.;
	if (profile == 3)
		side = -side;
	const double offset = side * (250. + 120. * draw(seed, 0, 72));
	const double height_draw = draw(seed, 0, 73);
	BlackbirdRoute pass{{heading[2] * offset, 90. + 65. * height_draw, -heading[0] * offset}, heading, -side * bank};
	if (profile == 1 || profile == 2) {
		const double pitch = (2. + 2. * draw(seed, 0, 74)) * pi / 180.;
		const double horizontal = std::cos(pitch);
		pass.heading = {heading[0] * horizontal, (profile == 1 ? 1. : -1.) * std::sin(pitch), heading[2] * horizontal};
		pass.center[1] = 128. + 8. * height_draw;
	}
	return pass;
}
inline Vec pass_position(const BlackbirdRoute &route, double seconds) {
	return add(route.center, mul(route.heading, pass_speed * seconds));
}
inline int arrival(const Input &in, const BlackbirdRoute &route) {
	const double c = in.sound_speed;
	if (!finite(in.listener) || !std::isfinite(c) || c <= 0. || c >= pass_speed)
		return -1;
	const Vec relative = sub(in.listener, route.center);
	const double along = dot(relative, route.heading);
	const Vec perpendicular = sub(relative, mul(route.heading, along));
	const double distance = std::sqrt(dot(perpendicular, perpendicular));
	const double passage = along / pass_speed, mach = pass_speed / c;
	const double k = std::sqrt(mach * mach - 1.);
	// Minimize emission time plus propagation over the surveyed segment.
	// In warm air the unrestricted minimum can precede the first endpoint.
	const double emission = std::clamp(passage - distance / (pass_speed * k), -pass_half_time, pass_half_time);
	const double due = emission + std::hypot(distance, (emission - passage) * pass_speed) / c;
	if (!std::isfinite(due) || std::abs(due) >= pass_half_time)
		return -1;
	return int(std::ceil((double(pass_center_tick) / hz + due) * hz));
}
inline void fast_pass(State &s, const Input &in, bool continuous, Frame &f) {
	const double t = (double(in.tick - pass_center_tick) + in.fraction) / hz;
	if (std::abs(t) >= pass_half_time)
		return;
	if (!in.clear || in.sun_deg <= 3. || in.grants <= 0) {
		s.paid = s.paid || s.witnessed || s.credit > 0;
		s.witnessed = false;
		return;
	}
	const auto &route = s.blackbird_route;
	const Vec p = pass_position(route, t);
	if (visible(in, p, 19.)) {
		f[0] = 2;
		put(f, 3, p);
		put(f, 6, route.heading);
		f[33] = route.bank * (1. - ramp(150., 500., std::abs(t) * pass_speed));
		f[9] = 1. - ramp(1.40, pass_half_time, std::abs(t));
	}
	// A pilot facing away hears the same wave. Only continuous intervals
	// with a qualified listener can accumulate the quarter-second receipt.
	const bool eligible = in.witness && in.sound_allowed;
	if (s.credit || s.witnessed) {
		if (!continuous || in.listener != s.listener || in.sound_speed != s.sound_speed)
			s.paid = true;
	} else if (in.listener != s.listener || in.sound_speed != s.sound_speed) {
		s.listener = in.listener;
		s.sound_speed = in.sound_speed;
		s.arrival_tick = arrival(in, route);
	}
	if (!s.paid) {
		if (!eligible || !s.witnessed || in.tick - s.last_tick > 12)
			s.credit = 0;
		if (continuous && s.witnessed && eligible && in.tick > s.last_tick && in.tick - s.last_tick <= 12)
			s.credit = std::min(60, s.credit + int(in.tick - s.last_tick));
		const int due = s.arrival_tick;
		if (due >= 0 && in.tick >= due) {
			f[29] = s.last_tick >= 0 && s.last_tick < due && s.credit >= 60 && continuous &&
			        in.tick - s.last_tick <= 12 && in.sound_allowed;
			s.paid = true;
		}
	}
	s.witnessed = eligible;
}
inline void disc(const Input &in, Frame &f) {
	const double t = (in.tick + in.fraction) / hz;
	if (t >= 12. || in.grants <= 0)
		return;
	const Vec origin{-1080., 460., -2050.}, hold{-290., 420., -1800.}, push{100., 472., -1820.};
	Vec p = add(origin, mul(sub(hold, origin), ramp(0., 3.2, t)));
	if (t > 3.2)
		p = add(hold, {1.8 * ramp(3.2, 9.8, t), .6 * ramp(3.2, 9.8, t), 0});
	if (t > 9.8)
		p = add(add(hold, {1.8, .6, 0}), mul(sub(push, add(hold, {1.8, .6, 0})), ramp(9.8, 10.5, t)));
	if (t > 10.5)
		p = add(push, mul({1700., 610., -220.}, ramp(10.5, 12., t)));
	if (!visible(in, p, 7.))
		return;
	f[0] = 3;
	put(f, 3, p);
	put(f, 6, {1., 0., 0.});
	f[9] = ramp(0., .32, t) * (1. - ramp(11.72, 12., t));
	f[32] = in.reduced_flashes ? 0. : .32 * t;
	f[33] = .21 * ramp(9.8, 10.5, t);
}
inline Frame sample(State &s, const Input &in) {
	Frame f{};
	if (!valid(in)) {
		s = State{};
		return f;
	}
	if (!s.initialized || in.seed != s.seed || in.tick < s.last_tick) {
		s = State{};
		s.initialized = true;
		s.seed = in.seed;
		if (in.fixture == blackbird)
			s.blackbird_route = blackbird_route(in.seed);
	}
	const Tick whole = s.last_tick < 0 ? 0 : in.tick - s.last_tick;
	const double dt = double(whole) + (in.fraction - s.last_frac);
	const bool continuous =
	    in.history && s.last_tick >= 0 && dt >= 0. && (whole < 24 || (whole == 24 && in.fraction <= s.last_frac));
	f[10] = 1. - ramp(-4., 3., in.sun_deg);
	f[26] = in.moon;
	f[27] = in.pixel_height;
	f[28] = in.reduced_flashes;
	f[13] = 1.;
	if (in.fixture == blackbird) {
		fast_pass(s, in, continuous, f);
	} else if (in.clear && in.grants > 0) {
		if (in.fixture == saucer)
			disc(in, f);
		else if (in.fixture == eastbound || in.fixture == westbound || in.fixture == old_ice ||
		         (in.fixture == natural && in.traffic))
			jet(s, in, dt, continuous, f);
	}
	meteor(s, in, continuous, f);
	s.last_tick = in.tick;
	s.last_frac = in.fraction;
	s.last_sun = in.sun_deg;
	return f;
}
} // namespace ambient_passes
