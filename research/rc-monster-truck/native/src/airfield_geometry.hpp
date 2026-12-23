// SPDX-License-Identifier: MIT
// Copyright (c) 2026 OpenRCsimulator contributors
// Stateless float64 copies of GroundTerrain._sample_microrelief_validated and
// AirfieldTrack.sample. Lake composition remains in the caller.
//
// NK-15c: the course (TrackT, sample_track and the bounds) is generic over its scalar. The ground vehicles use
// double; the flight kernel (research/native-kernel/src/nk_rc_track.hpp) uses its left-first nk::R, whose operand
// order GDScript's results depend on. Keep each expression in the order AirfieldTrack writes it. A scalar other than
// double supplies geometry_abs, geometry_sqrt, maxf and clampf in its own namespace.
#pragma once

#include <array>
#include <cmath>
#include <cstddef>
#include <cstdint>
#include <limits>

namespace openrc::airfield_geometry {

constexpr std::size_t kSurfaceStride = 6;
constexpr std::size_t kMaximumSurfaceRows = 4096;
constexpr std::size_t kMaximumFeaturesPerGroup = 16;
constexpr std::size_t kMaximumMounds = 32;
constexpr double kTau = 6.2831853071795864769;
constexpr double kEdgeBlend = 0.5;

template <typename S>
struct FeatureT {
	S north = 0.0;
	S east = 0.0;
	S height = 0.0;
	S approach = 0.0;
	S deck = 0.0;
	S descent = 0.0;
	S width = 0.0;
	S diagonal = 0.0;
};

// RCV-52: AirfieldTrack._mound_sample. The axis is a unit north/east vector.
template <typename S>
struct MoundT {
	S north = 0.0;
	S east = 0.0;
	S height = 0.0;
	S along = 1.0;
	S across = 1.0;
	S axis_north = 1.0;
	S axis_east = 0.0;
};

template <typename S>
struct TrackT {
	bool present = false;
	bool figure_eight = false;
	S sine = 0.0;
	S cosine = 1.0;
	S center_north = 0.0;
	S center_east = 0.0;
	S length = 0.0;
	S radius = 0.0;
	S lane_width = 0.0;
	S shoulder = 0.0;
	S pad_height = 0.0;
	S bank_height = 0.0;
	S east_lip = 0.0;
	S technical_width = 0.0;
	S access_north_min = 0.0;
	S access_north_max = 0.0;
	S access_east = 0.0;
	S access_width = 0.0;
	std::array<FeatureT<S>, 2 * kMaximumFeaturesPerGroup> features{};
	std::size_t feature_count = 0;
	bool sculpted = false;
	S berm_back = 0.0;
	S relief_margin = 0.0;
	std::array<MoundT<S>, kMaximumMounds> mounds{};
	std::size_t mound_count = 0;
	S mound_cap = 0.0;
};

enum class FeatureId { NONE, DIRT_LOOP, WALL_SLALOM, ACCESS, BANKED_TURN, CUSTOM };

template <typename S>
struct OverlayT {
	S height = 0.0;
	S dn = 0.0;
	S de = 0.0;
	S coverage = 0.0;
	FeatureId feature = FeatureId::NONE;
	std::size_t custom_feature = 0;
};

using Feature = FeatureT<double>;
using Mound = MoundT<double>;
using Track = TrackT<double>;
using Overlay = OverlayT<double>;

inline double clampf(double value, double low, double high) {
	return value < low ? low : (value > high ? high : value);
}

inline double maxf(double a, double b) { return a > b ? a : b; }
inline double geometry_abs(double value) { return std::fabs(value); }
inline double geometry_sqrt(double value) { return std::sqrt(value); }

template <typename S>
inline S signf(S value) {
	return value > 0.0 ? S(1.0) : (value < 0.0 ? S(-1.0) : S(0.0));
}

inline bool valid_surface_table(const double *surfaces, std::size_t size) {
	if (size == 0) return true; // Explicit flat fixture.
	if (size % kSurfaceStride != 0 || size / kSurfaceStride > kMaximumSurfaceRows) return false;
	const std::size_t rows = size / kSurfaceStride;
	const std::size_t outside = (rows - 1) * kSurfaceStride;
	const double inf = std::numeric_limits<double>::infinity();
	if (surfaces[outside] != -inf || surfaces[outside + 1] != inf ||
			surfaces[outside + 2] != -inf || surfaces[outside + 3] != inf) return false;
	for (std::size_t row = 0; row < rows; ++row) {
		const std::size_t i = row * kSurfaceStride;
		const double friction = surfaces[i + 4];
		const double rolling = surfaces[i + 5];
		if (!std::isfinite(friction) || friction < 0.05 || friction > 1.0 ||
				!std::isfinite(rolling) || rolling < 0.5 || rolling > 20.0) return false;
		if (row == rows - 1) continue;
		if (!std::isfinite(surfaces[i]) || !std::isfinite(surfaces[i + 1]) ||
				!std::isfinite(surfaces[i + 2]) || !std::isfinite(surfaces[i + 3]) ||
				surfaces[i + 1] <= surfaces[i] || surfaces[i + 3] <= surfaces[i + 2]) return false;
	}
	return true;
}

inline double amplitude_for_rolling_factor(double factor) {
	if (factor == 0.5) return 0.0;
	const double t = clampf((factor - 2.5) / (7.5 - 2.5), 0.0, 1.0);
	return 0.001 + (0.007 - 0.001) * t;
}

inline void edge_value_slope(double value, double &out, double &slope) {
	out = 0.0;
	slope = 0.0;
	if (value >= kEdgeBlend) {
		out = 1.0;
	} else if (value > 0.0) {
		const double t = value / kEdgeBlend;
		out = t * t * (3.0 - 2.0 * t);
		slope = 6.0 * t * (1.0 - t) / kEdgeBlend;
	}
}

inline std::array<double, 3> sample_terrain(double north, double east,
		const double *surfaces, std::size_t size, double (*sine)(double), double (*cosine)(double)) {
	if (size == 0) return {0.0, 0.0, 0.0};
	const std::size_t rows = size / kSurfaceStride;
	const std::size_t last = (rows - 1) * kSurfaceStride;
	double amplitude = amplitude_for_rolling_factor(surfaces[last + 5]);
	double amplitude_north = 0.0;
	double amplitude_east = 0.0;
	for (std::size_t row = rows - 1; row > 0;) {
		--row;
		const std::size_t i = row * kSurfaceStride;
		const double north_low_value = north - surfaces[i];
		const double north_high_value = surfaces[i + 1] - north;
		const double east_low_value = east - surfaces[i + 2];
		const double east_high_value = surfaces[i + 3] - east;
		double north_low, north_low_slope, north_high, north_high_slope;
		double east_low, east_low_slope, east_high, east_high_slope;
		edge_value_slope(north_low_value, north_low, north_low_slope);
		edge_value_slope(north_high_value, north_high, north_high_slope);
		edge_value_slope(east_low_value, east_low, east_low_slope);
		edge_value_slope(east_high_value, east_high, east_high_slope);
		const double mask_north = north_low * north_high;
		const double mask_east = east_low * east_high;
		const double mask = mask_north * mask_east;
		const double mask_gradient_north = (north_low_slope * north_high - north_low * north_high_slope) * mask_east;
		const double mask_gradient_east = (east_low_slope * east_high - east_low * east_high_slope) * mask_north;
		const double target = amplitude_for_rolling_factor(surfaces[i + 5]);
		const double difference = target - amplitude;
		amplitude_north = amplitude_north * (1.0 - mask) + difference * mask_gradient_north;
		amplitude_east = amplitude_east * (1.0 - mask) + difference * mask_gradient_east;
		amplitude += difference * mask;
	}
	constexpr double waves[3][5] = {
		{0.45, 1.2, 0.8, 0.6, 0.17},
		{0.35, 0.73, -0.35, 0.9367496998, 2.11},
		{0.20, 0.41, 0.6, -0.8, 4.73},
	};
	double wave = 0.0;
	double wave_north = 0.0;
	double wave_east = 0.0;
	for (const auto &term : waves) {
		const double weight = term[0];
		const double wavelength = term[1];
		const double direction_north = term[2];
		const double direction_east = term[3];
		const double phase = kTau * (direction_north * north + direction_east * east) / wavelength + term[4];
		wave += weight * sine(phase);
		const double slope_scale = weight * kTau / wavelength * cosine(phase);
		wave_north += slope_scale * direction_north;
		wave_east += slope_scale * direction_east;
	}
	const double height = amplitude * wave;
	return {height, amplitude_north * wave + amplitude * wave_north,
			amplitude_east * wave + amplitude * wave_east};
}

template <typename S>
inline std::array<S, 2> band(S offset, S half, S shoulder) {
	const S edge_t = (geometry_abs(offset) - half) / shoulder;
	S edge_value = 0.0;
	S edge_slope = 0.0;
	if (edge_t <= 0.0) {
		edge_value = 0.0;
		edge_slope = 0.0;
	} else if (edge_t >= 1.0) {
		edge_value = 1.0;
		edge_slope = 0.0;
	} else {
		edge_value = edge_t * edge_t * (3.0 - 2.0 * edge_t);
		edge_slope = 6.0 * edge_t * (1.0 - edge_t);
	}
	return {1.0 - edge_value, -edge_slope * signf(offset) / shoulder};
}

// The relief's run beyond the lane: the dirt shoulder, or the grassed relief where it reaches further. Every edge test
// of the course (sample_track, height_upper_bound, bounds_ne, the flight kernel's hull sweep) uses this one.
template <typename S>
inline S relief_skirt(const TrackT<S> &track) {
	return maxf(track.shoulder, track.relief_margin);
}

template <typename S>
inline OverlayT<S> sample_track(const TrackT<S> &track, S north, S east) {
	OverlayT<S> out;
	if (!track.present) return out;
	const S n = north - track.center_north;
	const S e = east - track.center_east;
	const S length = track.length;
	const S radius = track.radius;
	const S half = track.lane_width * 0.5;
	const S shoulder = track.shoulder;
	const S skirt = relief_skirt(track);
	if (geometry_abs(e) > length + radius + half + skirt || north < track.access_north_min - shoulder ||
			(geometry_abs(n) > radius + half + skirt && north > track.center_north)) return out;
	S radial_n, radial_e, lateral;
	if (track.figure_eight && geometry_abs(e) * track.cosine + geometry_abs(n) * track.sine < length * track.cosine) {
		// Straight tangent to each mirrored lobe of the eight.
		lateral = geometry_abs(n) * track.cosine - geometry_abs(e) * track.sine;
		radial_n = signf(n) * track.cosine;
		radial_e = -signf(e) * track.sine;
	} else {
		const S excess_e = track.figure_eight ? geometry_abs(e) - length : e - clampf(e, -length, length);
		const S distance = geometry_sqrt(n * n + excess_e * excess_e);
		radial_n = distance > 1e-12 ? n / distance : S(0.0);
		radial_e = distance > 1e-12 ? excess_e / distance : S(0.0);
		if (track.figure_eight) radial_e *= signf(e);
		lateral = distance - radius;
	}
	const auto strip = band<S>(lateral, half, shoulder);
	S coverage = strip[0];
	S cn = strip[1] * radial_n;
	S ce = strip[1] * radial_e;
	FeatureId feature = coverage > 0.0 ? FeatureId::DIRT_LOOP : FeatureId::NONE;
	if (track.figure_eight && coverage < 1.0) {
		const auto other = band<S>(geometry_abs(n) * track.cosine + geometry_abs(e) * track.sine, half, shoulder);
		if (other[0] > 0.0) {
			cn = cn * (1.0 - other[0]) + (1.0 - coverage) * other[1] * track.cosine * signf(n);
			ce = ce * (1.0 - other[0]) + (1.0 - coverage) * other[1] * track.sine * signf(e);
			coverage += (1.0 - coverage) * other[0];
			feature = FeatureId::DIRT_LOOP;
		}
	} else if (coverage < 1.0) {
		const auto technical_n = band<S>(n, track.technical_width * 0.5, shoulder);
		const auto technical_e = band<S>(e, length + radius, shoulder);
		const S technical = technical_n[0] * technical_e[0];
		if (technical > coverage) {
			coverage = technical;
			cn = technical_n[1] * technical_e[0];
			ce = technical_n[0] * technical_e[1];
			feature = FeatureId::WALL_SLALOM;
		}
	}
	if (coverage < 1.0) {
		const auto access_n = band<S>(north - (track.access_north_min + track.access_north_max) * 0.5,
				(track.access_north_max - track.access_north_min) * 0.5, shoulder);
		const auto access_e = band<S>(east - track.access_east, track.access_width * 0.5, shoulder);
		const S access_mask = access_n[0] * access_e[0];
		if (access_mask > coverage) {
			coverage = access_mask;
			cn = access_n[1] * access_e[0];
			ce = access_n[0] * access_e[1];
			feature = FeatureId::ACCESS;
		}
	}
	S height = track.pad_height * coverage;
	S dn = track.pad_height * cn;
	S de = track.pad_height * ce;
	const S turn_t = (geometry_abs(e) - (length - 2.0)) / 3.5;
	S turn_value = 0.0;
	S turn_slope = 0.0;
	if (turn_t <= 0.0) {
		turn_value = 0.0;
		turn_slope = 0.0;
	} else if (turn_t >= 1.0) {
		turn_value = 1.0;
		turn_slope = 0.0;
	} else {
		turn_value = turn_t * turn_t * (3.0 - 2.0 * turn_t);
		turn_slope = 6.0 * turn_t * (1.0 - turn_t);
	}
	const S turn_e = turn_slope * signf(e) / 3.5;
	const S across = clampf((lateral + half) / (2.0 * half), S(0.0), S(1.0));
	const S across_d = lateral > -half && lateral < half ? 1.0 / (2.0 * half) : S(0.0);
	S bank_slope = 0.0;
	S bank_shape_value = 0.0;
	if (across <= 0.0) {
		bank_shape_value = 0.0;
		bank_slope = 0.0;
	} else if (across >= 1.0) {
		bank_shape_value = 1.0;
		bank_slope = 0.0;
	} else {
		bank_shape_value = across * across * (3.0 - 2.0 * across);
		bank_slope = 6.0 * across * (1.0 - across);
	}
	S bank = track.bank_height * bank_shape_value;
	S bank_d = track.bank_height * bank_slope * across_d;
	if (e > 0.0 && across > 0.5 && track.east_lip > 0.0) {
		const S lip = 2.0 * across - 1.0;
		bank += track.east_lip * lip * lip * (3.0 - 2.0 * lip);
		bank_d += track.east_lip * 12.0 * lip * (1.0 - lip) * across_d;
	}
	const auto back = track.sculpted && lateral > half ? band<S>(lateral, half, track.berm_back) : strip;
	height += bank * turn_value * back[0];
	dn += turn_value * (bank_d * back[0] + bank * back[1]) * radial_n;
	de += turn_value * (bank_d * back[0] + bank * back[1]) * radial_e + bank * turn_e * back[0];
	if (turn_value * strip[0] > 0.05) feature = FeatureId::BANKED_TURN;
	for (std::size_t i = 0; i < track.feature_count; ++i) {
		const FeatureT<S> &ramp = track.features[i];
		const S s = ramp.diagonal * track.sine;
		const S offset = track.figure_eight
				? (east - ramp.east) * track.cosine + (north - ramp.north) * s
				: east - ramp.east;
		const S deck = ramp.deck;
		S along_value = 0.0;
		S along_slope = 0.0;
		if (offset < -deck * 0.5) {
			const S approach = ramp.approach;
			const S t = (offset + deck * 0.5 + approach) / approach;
			if (t <= 0.0) continue;
			if (t >= 1.0) {
				along_value = 1.0;
			} else {
				along_value = t * t * (3.0 - 2.0 * t);
				along_slope = 6.0 * t * (1.0 - t) / approach;
			}
		} else {
			const S descent = ramp.descent;
			const S t = (offset - deck * 0.5) / descent;
			S down_slope = 0.0;
			if (t >= 1.0) continue;
			if (t <= 0.0) {
				along_value = 1.0;
			} else {
				along_value = 1.0 - t * t * (3.0 - 2.0 * t);
				down_slope = 6.0 * t * (1.0 - t);
			}
			along_slope = -down_slope / descent;
		}
		if (along_value == 0.0) continue;
		const S cross_offset = track.figure_eight
				? (north - ramp.north) * track.cosine - (east - ramp.east) * s
				: north - ramp.north;
		const auto cross = band<S>(cross_offset, ramp.width * 0.5, shoulder);
		const S h = ramp.height;
		height += h * along_value * cross[0];
		const S along_n = h * along_slope * cross[0];
		const S across_n = h * along_value * cross[1];
		dn += track.figure_eight ? along_n * s + across_n * track.cosine : across_n;
		de += track.figure_eight ? along_n * track.cosine - across_n * s : along_n;
		if (cross[0] > 0.0) {
			feature = FeatureId::CUSTOM;
			out.custom_feature = i;
		}
	}
	if (track.sculpted) {
		S mound_height = 0.0;
		S mound_n = 0.0;
		S mound_e = 0.0;
		for (std::size_t i = 0; i < track.mound_count; ++i) {
			const MoundT<S> &mound = track.mounds[i];
			const S delta_n = north - mound.north;
			const S delta_e = east - mound.east;
			if (geometry_abs(delta_n) >= mound.along || geometry_abs(delta_e) >= mound.along) continue;
			const S a = (delta_n * mound.axis_north + delta_e * mound.axis_east) / mound.along;
			const S b = (delta_e * mound.axis_north - delta_n * mound.axis_east) / mound.across;
			const S q = a * a + b * b;
			if (q >= 1.0) continue;
			const S fall = 1.0 - q;
			mound_height += mound.height * fall * fall;
			const S slope = -4.0 * mound.height * fall;
			mound_n += slope * (a * mound.axis_north / mound.along - b * mound.axis_east / mound.across);
			mound_e += slope * (a * mound.axis_east / mound.along + b * mound.axis_north / mound.across);
		}
		height += mound_height;
		dn += mound_n;
		de += mound_e;
	}
	out.height = height;
	out.dn = dn;
	out.de = de;
	out.coverage = coverage;
	out.feature = feature;
	return out;
}

// AirfieldTrack.max_height_m: the additive elevation's bound over the whole course.
template <typename S>
inline S max_height(const TrackT<S> &track) {
	S bound = track.pad_height + track.bank_height + track.east_lip + track.mound_cap;
	for (std::size_t i = 0; i < track.feature_count; ++i) bound += track.features[i].height;
	return bound;
}

// AirfieldTrack.bounds_ne: north min/max, east min/max of everything the course raises.
template <typename S>
inline std::array<S, 4> bounds_ne(const TrackT<S> &track) {
	const S shoulder = track.shoulder;
	const S half = track.lane_width * 0.5;
	S reach = track.length + track.radius + half + shoulder;
	const S technical = track.technical_width * 0.5 + shoulder;
	const S extra = maxf(S(0.0), (track.sculpted ? track.relief_margin : shoulder) - shoulder);
	reach += extra;
	S north_max = maxf(track.center_north + track.radius + half + shoulder + extra, track.center_north + technical);
	north_max = maxf(north_max, track.access_north_max + shoulder);
	return {track.access_north_min - shoulder, north_max, track.center_east - reach, track.center_east + reach};
}

// AirfieldTrack._ramp's height fraction.
template <typename S>
inline S ramp_value(S offset, S approach, S deck, S descent) {
	if (offset < -deck * 0.5) {
		const S t = (offset + deck * 0.5 + approach) / approach;
		return t <= 0.0 ? S(0.0) : (t >= 1.0 ? S(1.0) : t * t * (3.0 - 2.0 * t));
	}
	const S t = (offset - deck * 0.5) / descent;
	return t <= 0.0 ? S(1.0) : (t >= 1.0 ? S(0.0) : 1.0 - t * t * (3.0 - 2.0 * t));
}

// AirfieldTrack._eight_upper.
template <typename S>
inline S eight_upper(const TrackT<S> &track, S north, S east, S reach, S n, S e, S length, S radius, S half, S shoulder) {
	const S zero(0.0), one(1.0);
	const S sine = track.sine;
	const S cosine = track.cosine;
	S lateral = geometry_abs(n) * cosine - geometry_abs(e) * sine;
	if (geometry_abs(e) * cosine + geometry_abs(n) * sine >= length * cosine) {
		const S excess = geometry_abs(e) - length;
		lateral = geometry_sqrt(n * n + excess * excess) - radius;
	}
	const S buffer = geometry_sqrt(S(2.0)) * reach;
	const S strip = band<S>(maxf(zero, geometry_abs(lateral) - buffer), half, shoulder)[0];
	const S projected = (sine + cosine) * reach;
	const S other = band<S>(maxf(zero, geometry_abs(n) * cosine + geometry_abs(e) * sine - projected), half, shoulder)[0];
	const S an = north - (track.access_north_min + track.access_north_max) * 0.5;
	const S access_upper = band<S>(maxf(zero, geometry_abs(an) - reach),
			(track.access_north_max - track.access_north_min) * 0.5, shoulder)[0] *
		band<S>(maxf(zero, geometry_abs(east - track.access_east) - reach), track.access_width * 0.5, shoulder)[0];
	S height = track.pad_height * maxf(strip + (1.0 - strip) * other, access_upper);
	const S across = clampf((lateral + buffer + half) / (2.0 * half), zero, one);
	const S turn = clampf((geometry_abs(e) + reach - (length - 2.0)) / 3.5, zero, one);
	S bank = track.bank_height * (across * across * (3.0 - 2.0 * across));
	if (e + reach > 0.0 && across > 0.5) {
		const S lip = 2.0 * across - 1.0;
		bank += track.east_lip * lip * lip * (3.0 - 2.0 * lip);
	}
	S back = strip;
	if (track.sculpted) back = band<S>(maxf(zero, geometry_abs(lateral) - buffer), half, track.berm_back)[0];
	height += bank * (turn * turn * (3.0 - 2.0 * turn)) * back;
	for (std::size_t i = 0; i < track.mound_count; ++i) {
		const MoundT<S> &mound = track.mounds[i];
		const S mn = north - mound.north;
		const S me = east - mound.east;
		const S a = maxf(zero, geometry_abs(mn * mound.axis_north + me * mound.axis_east) - buffer) / mound.along;
		const S b = maxf(zero, geometry_abs(me * mound.axis_north - mn * mound.axis_east) - buffer) / mound.across;
		const S fall = maxf(zero, 1.0 - a * a - b * b);
		height += mound.height * fall * fall;
	}
	for (std::size_t i = 0; i < track.feature_count; ++i) {
		const FeatureT<S> &ramp = track.features[i];
		const S slope = ramp.diagonal * sine;
		const S delta_n = north - ramp.north;
		const S delta_e = east - ramp.east;
		const S offset = delta_e * cosine + delta_n * slope;
		const S nearest = signf(offset) * maxf(zero, geometry_abs(offset) - projected);
		const S along = ramp_value<S>(nearest, ramp.approach, ramp.deck, ramp.descent);
		if (along == 0.0) continue;
		const S lateral_offset = delta_n * cosine - delta_e * slope;
		const S cross = band<S>(maxf(zero, geometry_abs(lateral_offset) - projected), ramp.width * 0.5, shoulder)[0];
		height += ramp.height * along * cross;
	}
	return height;
}

// AirfieldTrack.height_upper_bound: a conservative height envelope over the square of half-side `reach`.
template <typename S>
inline S height_upper_bound(const TrackT<S> &track, S north, S east, S reach) {
	const S zero(0.0), one(1.0);
	if (!track.present) return zero;
	const S n = north - track.center_north;
	const S e = east - track.center_east;
	const S length = track.length;
	const S radius = track.radius;
	const S half = track.lane_width * 0.5;
	const S shoulder = track.shoulder;
	const S skirt = relief_skirt(track);
	if (geometry_abs(e) - reach > length + radius + half + skirt || north + reach < track.access_north_min - shoulder ||
			n - reach > radius + half + skirt) return zero;
	if (track.figure_eight) return eight_upper<S>(track, north, east, reach, n, e, length, radius, half, shoulder);
	const S minimum_n = maxf(zero, geometry_abs(n) - reach);
	const S minimum_e = maxf(zero, geometry_abs(e) - reach - length);
	const S maximum_n = geometry_abs(n) + reach;
	const S maximum_e = maxf(zero, geometry_abs(e) + reach - length);
	const S distance_low = geometry_sqrt(minimum_n * minimum_n + minimum_e * minimum_e);
	const S distance_high = geometry_sqrt(maximum_n * maximum_n + maximum_e * maximum_e);
	const S lateral_distance = maxf(zero, maxf(distance_low - radius, radius - distance_high));
	const S strip = band<S>(lateral_distance, half, shoulder)[0];
	const S technical = band<S>(maxf(zero, geometry_abs(n) - reach), track.technical_width * 0.5, shoulder)[0] *
		band<S>(maxf(zero, geometry_abs(e) - reach), length + radius, shoulder)[0];
	const S access_n = north - (track.access_north_min + track.access_north_max) * 0.5;
	const S access_e = east - track.access_east;
	const S access_upper = band<S>(maxf(zero, geometry_abs(access_n) - reach),
			(track.access_north_max - track.access_north_min) * 0.5, shoulder)[0] *
		band<S>(maxf(zero, geometry_abs(access_e) - reach), track.access_width * 0.5, shoulder)[0];
	S height = track.pad_height * maxf(strip, maxf(technical, access_upper));
	const S across = clampf((distance_high - radius + half) / (2.0 * half), zero, one);
	const S turn = clampf((geometry_abs(e) + reach - (length - 2.0)) / 3.5, zero, one);
	height += track.bank_height * (across * across * (3.0 - 2.0 * across)) * (turn * turn * (3.0 - 2.0 * turn)) * strip;
	for (std::size_t i = 0; i < track.feature_count; ++i) {
		const FeatureT<S> &ramp = track.features[i];
		const S offset = east - ramp.east;
		const S nearest = signf(offset) * maxf(zero, geometry_abs(offset) - reach);
		const S along = ramp_value<S>(nearest, ramp.approach, ramp.deck, ramp.descent);
		if (along == 0.0) continue;
		const S cross = band<S>(maxf(zero, geometry_abs(north - ramp.north) - reach), ramp.width * 0.5, shoulder)[0];
		height += ramp.height * along * cross;
	}
	return height;
}

} // namespace openrc::airfield_geometry
