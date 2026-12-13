// SC-FIREFLY / SC-RAINBOW. Detached scene-linear presentation, in render metres.
// The host replaces State on session/field changes and grants each draw separately.
#pragma once

#include <algorithm>
#include <array>
#include <cmath>
#include <cstdint>
#include <limits>

namespace openrc::ambient_habitat {
constexpr double invalid = std::numeric_limits<double>::quiet_NaN();
constexpr double pi = 3.14159265358979323846;
struct Point {
	double x = invalid, y = invalid, z = invalid;
};
inline bool finite(Point p) { return std::isfinite(p.x) && std::isfinite(p.y) && std::isfinite(p.z); }
inline Point add(Point a, Point b) { return {a.x + b.x, a.y + b.y, a.z + b.z}; }
inline Point subtract(Point a, Point b) { return {a.x - b.x, a.y - b.y, a.z - b.z}; }
inline double length(Point p) { return std::hypot(p.x, p.y, p.z); }
inline double dot(Point a, Point b) { return a.x * b.x + a.y * b.y + a.z * b.z; }

struct Input {
	std::uint64_t tick = 0;
	double fraction = 0;
	std::uint32_t seed = 0;
	bool cut = false, fireflies = false, spray = false, rainbow = false, reduced_flashes = false;
	Point eye, toward_sun, direct_rgb, storm_center, storm_radii, wind;
	double solar_elevation_deg = invalid, rain_mm_h = invalid;
	double spray_incident = 0, storm_incident = 0, storm_wetness = 0;
	std::array<Point, 5> anchors{}; // Four surveyed meadow patches and one crop-parcel nozzle.
};
struct State {
	double end = -1, begin = 0, wet_since = 0;
	Point wind;
	std::uint32_t seed = 0;
	std::array<std::int64_t, 3> reply_events{{-1, -1, -1}};
};
// [0..2] counts/enabled, [3..8] solar dir/RGB, [9..16] rain centre/radii/light/wet,
// [17..20] nozzle/light, [21..44] eight emitter-relative spray points.
// [51..158] compact (x,y,z,signal) rows. Negative signal identifies a perched reply.
struct Frame {
	std::array<double, 159> packet{};
};
inline void put(Frame &out, int where, Point p) {
	out.packet[where] = p.x;
	out.packet[where + 1] = p.y;
	out.packet[where + 2] = p.z;
}
inline double smooth(double u) {
	u = std::clamp(u, 0., 1.);
	return u * u * (3. - 2. * u);
}
inline std::uint32_t mix(std::uint32_t a) {
	a ^= a >> 16;
	a *= 0x7feb352du;
	a ^= a >> 15;
	a *= 0x846ca68bu;
	return a ^ (a >> 16);
}
inline std::uint32_t key(std::uint32_t seed, int id, std::int64_t event, unsigned channel) {
	const auto e = static_cast<std::uint64_t>(event);
	auto h = mix(mix(seed + 0x918259bdu) + static_cast<unsigned>(id));
	h = mix(h + channel);
	h = mix(h + static_cast<std::uint32_t>(e));
	return mix(h + static_cast<std::uint32_t>(e >> 32));
}
inline double unit(std::uint32_t seed, int id, unsigned channel) {
	return key(seed, id, 0, channel) / 4294967296.;
}
inline double ramp_area(double u) {
	u = std::clamp(u, 0., 1.);
	return u * u * u * (1. - .5 * u);
}
inline double area(double u) {
	constexpr double rise = .35;
	return u < rise ? rise * ramp_area(u / rise) : .5 - (1. - rise) * ramp_area((1. - u) / (1. - rise));
}
inline double pulse(double a, double b, double start, double width) {
	if (b <= start || a >= start + width || b <= a)
		return 0;
	return width * (area((b - start) / width) - area((a - start) / width)) / (b - a);
}
inline void insects(State &state, const Input &in, Frame &out, bool history) {
	if (!in.fireflies || in.reduced_flashes || !std::isfinite(in.solar_elevation_deg) || !finite(in.wind) ||
	    !(in.rain_mm_h >= 0.) || !std::isfinite(in.rain_mm_h)) {
		state.reply_events.fill(-1);
		return;
	}
	const double weight = smooth((in.solar_elevation_deg + 12.) / 5.) *
	                      smooth((1. - in.solar_elevation_deg) / 4.) * smooth((4. - length(in.wind)) / 3.) *
	                      smooth(1. - in.rain_mm_h / 1.5);
	if (weight <= 0) {
		state.reply_events.fill(-1);
		return;
	}
	for (int id = 0; id < 24; ++id) {
		const Point anchor = in.anchors[id / 6];
		if (!finite(anchor))
			continue;
		const double distance = length(subtract(anchor, in.eye));
		const double fade = smooth((distance - .5)) * smooth((70. - distance) / 25.);
		const int period = 1320 + key(in.seed, id, 0, 0) % 289;
		const int phase = key(in.seed, id, 0, 1) % static_cast<unsigned>(period);
		const int width = 105 + key(in.seed, id, 0, 2) % 33;
		const auto cycle = static_cast<std::int64_t>(std::floor((state.end - phase) / period));
		const double rotation = 2 * pi * unit(in.seed, id, 6);
		const bool partner = id % 6 == 0 && id < 18;
		for (auto event = cycle - 1; event <= cycle + 1; ++event) {
			const double onset = static_cast<double>(phase + period * event) +
			                     static_cast<int>(key(in.seed, id, event, 3) % 61) - 30.;
			// Observe eligibility at the call even when it is offscreen. Ignore pre-session calls.
			if (partner && history && onset >= 0 && onset > state.begin && onset <= state.end)
				state.reply_events[id / 6] = key(in.seed, id, event, 4) % 3 == 0 ? event : -1;
			if (fade <= 0)
				continue;
			const double signal = pulse(state.begin, state.end, onset, width);
			const bool reply = partner && event >= 0 && state.reply_events[id / 6] == event;
			const double response = reply ? pulse(state.begin, state.end, onset + 480., 84.) : 0.;
			if (signal <= 0 && response <= 0)
				continue;
			const int row = 51 + 4 * static_cast<int>(out.packet[0]++);
			const double t = .5 * (std::max(state.begin, onset) + std::min(state.end, onset + width)) / 240.;
			const double local = t - onset / 240.;
			const double a = .86 * t + rotation, b = 1.27 * t + 2 * pi * unit(in.seed, id, 7);
			const double dx = .42 * std::sin(a) + .11 * std::sin(b) + .12 * std::tanh(.5 * in.wind.x);
			const double dz = .40 * std::cos(a) + .12 * std::cos(b) + .12 * std::tanh(.5 * in.wind.z);
			const Point flyer{.20 * std::cos(rotation) + dx,
			                  .56 + .055 * std::sin(b) - .09 * smooth((local + .32) / .32) +
			                      .37 * smooth(local / (width / 240.)) -
			                      .28 * smooth((local - width / 240.) / 1.18),
			                  .20 * std::sin(rotation) + dz};
			put(out, row, add(anchor, response > 0 ? Point{0, .27, 0} : flyer));
			out.packet[row + 3] =
			    fade * weight * (response > 0 ? -.65 * response : signal * (.76 + .24 * unit(in.seed, id, 8)));
		}
	}
}
inline bool solar_valid(const Input &in) {
	return finite(in.toward_sun) && std::abs(length(in.toward_sun) - 1.) < .001 && in.toward_sun.y > .02 &&
	       finite(in.direct_rgb) && std::min({in.direct_rgb.x, in.direct_rgb.y, in.direct_rgb.z}) >= 0. &&
	       std::max({in.direct_rgb.x, in.direct_rgb.y, in.direct_rgb.z}) > 0.;
}
inline bool reaches_spectrum(const Input &in, Point center, double radius) {
	const Point ray = subtract(center, in.eye);
	const double d = length(ray);
	if (d <= radius)
		return true;
	const double angle = std::acos(std::clamp(-dot(ray, in.toward_sun) / d, -1., 1.));
	return angle <= 78. * pi / 180. + std::asin(radius / d);
}
inline Frame sample(State &state, const Input &in) {
	Frame out;
	if (!finite(in.eye) || !(in.fraction >= 0 && in.fraction <= 1.) || in.tick > (1ULL << 42)) {
		state = State{};
		return out;
	}
	const double now = static_cast<double>(in.tick) + in.fraction;
	const bool history =
	    state.end >= 0 && !in.cut && state.seed == in.seed && now >= state.end && now - state.end <= 12.;
	if (!history) {
		state.reply_events.fill(-1);
		state.wet_since = now;
	}
	if (!history || now > state.end)
		state.begin = history ? state.end : std::max(0., now - 1.);
	state.end = now;
	state.seed = in.seed;
	insects(state, in, out, history);
	const bool lit = solar_valid(in);
	if (lit) {
		put(out, 3, in.toward_sun);
		put(out, 6, in.direct_rgb);
	}
	if (lit && in.rainbow && finite(in.storm_center) && finite(in.storm_radii) &&
	    std::min({in.storm_radii.x, in.storm_radii.y, in.storm_radii.z}) > 0. && in.storm_incident > 0 &&
	    in.storm_incident <= 1. && in.storm_wetness > 0 && in.storm_wetness <= 1. &&
	    reaches_spectrum(in, in.storm_center, length(in.storm_radii))) {
		out.packet[1] = 1;
		put(out, 9, in.storm_center);
		put(out, 12, in.storm_radii);
		out.packet[15] = in.storm_incident;
		out.packet[16] = in.storm_wetness;
	}
	// Only known, steady wind is admitted. A changed sample starts fresh supported
	// parcel ages: no final gust may be applied retroactively to the stream.
	if (!finite(in.wind) || !finite(state.wind) || length(subtract(in.wind, state.wind)) > 1e-9 || !in.spray)
		state.wet_since = now;
	state.wind = in.wind;
	if (!in.spray || !finite(in.anchors[4]) || !finite(in.wind) || length(in.wind) > 4. ||
	    length(subtract(in.anchors[4], in.eye)) >= 180. || (now - state.wet_since) < 2.)
		return out;
	out.packet[2] = 1;
	put(out, 17, in.anchors[4]);
	out.packet[20] = lit && in.spray_incident >= 0 && in.spray_incident <= 1. ? in.spray_incident : 0.;
	const double flight = (5. + std::sqrt(25. + .90 * 9.81)) / 9.81; // y=0.45 + 5t - 0.5gt²
	const double supported = std::min(flight, (now - state.wet_since) / 240.);
	for (int j = 0; j < 8; ++j) {
		const double age = supported * j / 7.;
		const double emission = now / 240. - age;
		const double heading = .78 * std::sin(emission * .48);
		const double drag = -.8 * std::expm1(-age / .8);
		put(out, 21 + 3 * j,
		    {in.wind.x * age + (7. * std::sin(heading) - in.wind.x) * drag, .45 + 5. * age - 4.905 * age * age,
		     in.wind.z * age + (7. * std::cos(heading) - in.wind.z) * drag});
	}
	return out;
}
} // namespace openrc::ambient_habitat
