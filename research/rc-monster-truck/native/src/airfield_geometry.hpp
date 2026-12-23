// SPDX-License-Identifier: MIT
// Copyright (c) 2026 OpenRCsimulator contributors
// Stateless float64 copies of GroundTerrain._sample_microrelief_validated and
// AirfieldTrack.sample. Lake composition remains in the caller.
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

struct Feature {
	double north = 0.0;
	double east = 0.0;
	double height = 0.0;
	double approach = 0.0;
	double deck = 0.0;
	double descent = 0.0;
	double width = 0.0;
	double diagonal = 0.0;
};

// RCV-52: AirfieldTrack._mound_sample. The axis is a unit north/east vector.
struct Mound {
	double north = 0.0;
	double east = 0.0;
	double height = 0.0;
	double along = 1.0;
	double across = 1.0;
	double axis_north = 1.0;
	double axis_east = 0.0;
};

struct Track {
	bool present = false;
	bool figure_eight = false;
	double sine = 0.0;
	double cosine = 1.0;
	double center_north = 0.0;
	double center_east = 0.0;
	double length = 0.0;
	double radius = 0.0;
	double lane_width = 0.0;
	double shoulder = 0.0;
	double pad_height = 0.0;
	double bank_height = 0.0;
	double east_lip = 0.0;
	double technical_width = 0.0;
	double access_north_min = 0.0;
	double access_north_max = 0.0;
	double access_east = 0.0;
	double access_width = 0.0;
	std::array<Feature, 2 * kMaximumFeaturesPerGroup> features{};
	std::size_t feature_count = 0;
	bool sculpted = false;
	double berm_back = 0.0;
	double relief_margin = 0.0;
	std::array<Mound, kMaximumMounds> mounds{};
	std::size_t mound_count = 0;
};

enum class FeatureId { NONE, DIRT_LOOP, WALL_SLALOM, ACCESS, BANKED_TURN, CUSTOM };

struct Overlay {
	double height = 0.0;
	double dn = 0.0;
	double de = 0.0;
	double coverage = 0.0;
	FeatureId feature = FeatureId::NONE;
	std::size_t custom_feature = 0;
};

inline double clampf(double value, double low, double high) {
	return value < low ? low : (value > high ? high : value);
}

inline double signf(double value) {
	return value > 0.0 ? 1.0 : (value < 0.0 ? -1.0 : 0.0);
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

inline std::array<double, 2> band(double offset, double half, double shoulder) {
	const double edge_t = (std::fabs(offset) - half) / shoulder;
	double edge_value = 0.0;
	double edge_slope = 0.0;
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

inline Overlay sample_track(const Track &track, double north, double east) {
	Overlay out;
	if (!track.present) return out;
	const double n = north - track.center_north;
	const double e = east - track.center_east;
	const double length = track.length;
	const double radius = track.radius;
	const double half = track.lane_width * 0.5;
	const double shoulder = track.shoulder;
	const double skirt = track.relief_margin > shoulder ? track.relief_margin : shoulder;
	if (std::fabs(e) > length + radius + half + skirt || north < track.access_north_min - shoulder ||
			(std::fabs(n) > radius + half + skirt && north > track.center_north)) return out;
	double radial_n, radial_e, lateral;
	if (track.figure_eight && std::fabs(e) * track.cosine + std::fabs(n) * track.sine < length * track.cosine) {
		// Straight tangent to each mirrored lobe of the eight.
		lateral = std::fabs(n) * track.cosine - std::fabs(e) * track.sine;
		radial_n = signf(n) * track.cosine;
		radial_e = -signf(e) * track.sine;
	} else {
		const double excess_e = track.figure_eight ? std::fabs(e) - length : e - clampf(e, -length, length);
		const double distance = std::sqrt(n * n + excess_e * excess_e);
		radial_n = distance > 1e-12 ? n / distance : 0.0;
		radial_e = distance > 1e-12 ? excess_e / distance : 0.0;
		if (track.figure_eight) radial_e *= signf(e);
		lateral = distance - radius;
	}
	const auto strip = band(lateral, half, shoulder);
	double coverage = strip[0];
	double cn = strip[1] * radial_n;
	double ce = strip[1] * radial_e;
	FeatureId feature = coverage > 0.0 ? FeatureId::DIRT_LOOP : FeatureId::NONE;
	if (track.figure_eight && coverage < 1.0) {
		const auto other = band(std::fabs(n) * track.cosine + std::fabs(e) * track.sine, half, shoulder);
		if (other[0] > 0.0) {
			cn = cn * (1.0 - other[0]) + (1.0 - coverage) * other[1] * track.cosine * signf(n);
			ce = ce * (1.0 - other[0]) + (1.0 - coverage) * other[1] * track.sine * signf(e);
			coverage += (1.0 - coverage) * other[0];
			feature = FeatureId::DIRT_LOOP;
		}
	} else if (coverage < 1.0) {
		const auto technical_n = band(n, track.technical_width * 0.5, shoulder);
		const auto technical_e = band(e, length + radius, shoulder);
		const double technical = technical_n[0] * technical_e[0];
		if (technical > coverage) {
			coverage = technical;
			cn = technical_n[1] * technical_e[0];
			ce = technical_n[0] * technical_e[1];
			feature = FeatureId::WALL_SLALOM;
		}
	}
	if (coverage < 1.0) {
		const auto access_n = band(north - (track.access_north_min + track.access_north_max) * 0.5,
				(track.access_north_max - track.access_north_min) * 0.5, shoulder);
		const auto access_e = band(east - track.access_east, track.access_width * 0.5, shoulder);
		const double access_mask = access_n[0] * access_e[0];
		if (access_mask > coverage) {
			coverage = access_mask;
			cn = access_n[1] * access_e[0];
			ce = access_n[0] * access_e[1];
			feature = FeatureId::ACCESS;
		}
	}
	double height = track.pad_height * coverage;
	double dn = track.pad_height * cn;
	double de = track.pad_height * ce;
	const double turn_t = (std::fabs(e) - (length - 2.0)) / 3.5;
	double turn_value = 0.0;
	double turn_slope = 0.0;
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
	const double turn_e = turn_slope * signf(e) / 3.5;
	const double across = clampf((lateral + half) / (2.0 * half), 0.0, 1.0);
	const double across_d = lateral > -half && lateral < half ? 1.0 / (2.0 * half) : 0.0;
	double bank_slope = 0.0;
	double bank_shape_value = 0.0;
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
	double bank = track.bank_height * bank_shape_value;
	double bank_d = track.bank_height * bank_slope * across_d;
	if (e > 0.0 && across > 0.5 && track.east_lip > 0.0) {
		const double lip = 2.0 * across - 1.0;
		bank += track.east_lip * lip * lip * (3.0 - 2.0 * lip);
		bank_d += track.east_lip * 12.0 * lip * (1.0 - lip) * across_d;
	}
	const auto back = track.sculpted && lateral > half ? band(lateral, half, track.berm_back) : strip;
	height += bank * turn_value * back[0];
	dn += turn_value * (bank_d * back[0] + bank * back[1]) * radial_n;
	de += turn_value * (bank_d * back[0] + bank * back[1]) * radial_e + bank * turn_e * back[0];
	if (turn_value * strip[0] > 0.05) feature = FeatureId::BANKED_TURN;
	for (std::size_t i = 0; i < track.feature_count; ++i) {
		const Feature &ramp = track.features[i];
		const double s = ramp.diagonal * track.sine;
		const double offset = track.figure_eight
				? (east - ramp.east) * track.cosine + (north - ramp.north) * s
				: east - ramp.east;
		const double deck = ramp.deck;
		double along_value = 0.0;
		double along_slope = 0.0;
		if (offset < -deck * 0.5) {
			const double approach = ramp.approach;
			const double t = (offset + deck * 0.5 + approach) / approach;
			if (t <= 0.0) continue;
			if (t >= 1.0) {
				along_value = 1.0;
			} else {
				along_value = t * t * (3.0 - 2.0 * t);
				along_slope = 6.0 * t * (1.0 - t) / approach;
			}
		} else {
			const double descent = ramp.descent;
			const double t = (offset - deck * 0.5) / descent;
			double down_slope = 0.0;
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
		const double cross_offset = track.figure_eight
				? (north - ramp.north) * track.cosine - (east - ramp.east) * s
				: north - ramp.north;
		const auto cross = band(cross_offset, ramp.width * 0.5, shoulder);
		const double h = ramp.height;
		height += h * along_value * cross[0];
		const double along_n = h * along_slope * cross[0];
		const double across_n = h * along_value * cross[1];
		dn += track.figure_eight ? along_n * s + across_n * track.cosine : across_n;
		de += track.figure_eight ? along_n * track.cosine - across_n * s : along_n;
		if (cross[0] > 0.0) {
			feature = FeatureId::CUSTOM;
			out.custom_feature = i;
		}
	}
	if (track.sculpted) {
		double mound_height = 0.0;
		double mound_n = 0.0;
		double mound_e = 0.0;
		for (std::size_t i = 0; i < track.mound_count; ++i) {
			const Mound &mound = track.mounds[i];
			const double delta_n = north - mound.north;
			const double delta_e = east - mound.east;
			if (std::fabs(delta_n) >= mound.along || std::fabs(delta_e) >= mound.along) continue;
			const double a = (delta_n * mound.axis_north + delta_e * mound.axis_east) / mound.along;
			const double b = (delta_e * mound.axis_north - delta_n * mound.axis_east) / mound.across;
			const double q = a * a + b * b;
			if (q >= 1.0) continue;
			const double fall = 1.0 - q;
			mound_height += mound.height * fall * fall;
			const double slope = -4.0 * mound.height * fall;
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

} // namespace openrc::airfield_geometry
