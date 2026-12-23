// NK-15e: app/physics/rc_track_crossing.gd, the first contact of the crash hull with the circuit's raised dirt inside
// one tick, and FlightSession._rc_track_hit's whole-tick gates before it. The search is the reference's, operation by
// operation: the whole-hull proof (NK-15a), then conservative intervals per hull point, twice at most. A refusal here
// is the reference's own ok = false, which refuses the tick.
#pragma once

#include <array>
#include <cstdint>

#include "nk_hull.hpp"
#include "nk_rc_track.hpp"

namespace nk {

// FRACTION_TOLERANCE: the pinned GDScript parser rounds the spelling 5.960464477539063e-8 one ULP above C++'s 2^-24.
constexpr double kCrossingFractionTolerance = 0x1.0000000000001p-24;
constexpr double kCrossingLeafWidth = 9.094947017729282e-13; // LEAF_WIDTH, 2^-40
constexpr int64_t kCrossingMaxIntervals = 8192; // MAX_INTERVALS
constexpr double kCrossingRounding = 1.0e-12; // ROUNDING
constexpr double kCrossingPoseResolution = 1.0e-6; // POSE_RESOLUTION_M
// Depth-first over halvings of [0, 1] that stop at 2^-40 leaves at most one interval per level.
constexpr int kCrossingStack = 64;

struct CrossingGround {
	const SurfaceTable *surfaces = nullptr;
	const LakeTerrain *lake = nullptr;
	const RcTrack *track = nullptr;
	R gradient = 0.0; // crossing_terrain_gradient(surfaces)
};

struct CrossingResult {
	bool ok = false;
	R fraction = kInf;
	int64_t index = -1;
	R uncertainty = 0.0;
};

struct CrossingPose {
	std::array<R, 3> position{};
	R attitude[4];
};

// _terrain_gradient_bound.
inline R crossing_terrain_gradient(const std::vector<double> &surfaces) {
	if (surfaces.empty()) return 0.0;
	R bound = R(kReliefRough) * 6.0 / kEdgeBlend *
		maxf(0.0, static_cast<double>(static_cast<int64_t>(surfaces.size() / kSurfaceStride) - 1));
	for (const auto &wave : kWaves) {
		bound += R(kReliefRough) * wave[0] * kTau / wave[1] * sqrt_(R(wave[2]) * wave[2] + R(wave[3]) * wave[3]);
	}
	return bound;
}

// SceneryCollision._state_is_valid.
inline bool crossing_state_valid(const double *s) {
	for (int i = 0; i < 13; ++i) {
		if (!std::isfinite(s[i])) return false;
	}
	R q_norm = 0.0;
	for (int axis = 0; axis < 4; ++axis) q_norm = q_norm + R(s[6 + axis]) * R(s[6 + axis]);
	return is_finite(q_norm) && absf(q_norm - 1.0).v <= 1.0e-9;
}

// SceneryCollision.state_at_fraction for valid states: position and attitude only, the fields this search reads.
inline CrossingPose crossing_pose(const double *previous, const double *current, R at) {
	const R fraction = clampf(at, 0.0, 1.0);
	CrossingPose out;
	for (int axis = 0; axis < 3; ++axis) out.position[axis] = lerpf(previous[axis], current[axis], fraction);
	R dot = 0.0;
	for (int axis = 0; axis < 4; ++axis) dot += R(previous[6 + axis]) * R(current[6 + axis]);
	R q[4];
	for (int axis = 0; axis < 4; ++axis) {
		const R end = dot.v < 0.0 ? -R(current[6 + axis]) : R(current[6 + axis]);
		q[axis] = lerpf(previous[6 + axis], end, fraction);
	}
	const R n = sqrt_(q[0] * q[0] + q[1] * q[1] + q[2] * q[2] + q[3] * q[3]);
	for (int axis = 0; axis < 4; ++axis) out.attitude[axis] = q[axis] / n;
	return out;
}

inline std::array<R, 3> crossing_point(const CrossingPose &pose, const R *body_point) {
	const std::array<R, 3> arm = q_rotate3(pose.attitude, body_point);
	return {pose.position[0] + arm[0], pose.position[1] + arm[1], pose.position[2] + arm[2]};
}

inline R crossing_norm(const R *v) { return sqrt_(v[0] * v[0] + v[1] * v[1] + v[2] * v[2]); }

// _hull_clear (NK-15a).
inline bool crossing_hull_clear(const CrossingPose &start, const std::array<R, 3> &translation, const double *hull,
		int64_t hull_size, const CrossingGround &ground, R minimum_relief, R angular_bound, R horizontal_translation,
		R vertical_translation) {
	const R w = start.attitude[0], x = start.attitude[1], y = start.attitude[2], z = start.attitude[3];
	const R row_x = 2.0 * (x * z - w * y);
	const R row_y = 2.0 * (y * z + w * x);
	const R row_z = 1.0 - 2.0 * (x * x + y * y);
	R lowest = -kInf;
	R radius_squared = 0.0;
	for (int64_t at = 0; at < hull_size; at += 3) {
		const R px = hull[at], py = hull[at + 1], pz = hull[at + 2];
		lowest = maxf(lowest, row_x * px + row_y * py + row_z * pz);
		radius_squared = maxf(radius_squared, px * px + py * py + pz * pz);
	}
	const R radius = sqrt_(radius_squared);
	const R turn = angular_bound * radius;
	const R north = start.position[0] + 0.5 * translation[0];
	const R east = start.position[1] + 0.5 * translation[1];
	const R slack = 1.0e-9 * (1.0 + absf(north) + absf(east) + absf(start.position[2]) + radius);
	const R top = course::height_upper_bound(ground.track->geometry, north, east,
		radius + turn + 0.5 * horizontal_translation + slack) + slack;
	if (top.v < minimum_relief.v) return true;
	const R lowest_up = -start.position[2] - lowest - turn - vertical_translation - slack;
	return (top + max_height_validated(*ground.surfaces)).v <= lowest_up.v;
}

struct CrossingPoint {
	bool ok = false;
	R fraction = kInf;
	R uncertainty = 0.0;
};

// _point_first.
inline CrossingPoint crossing_point_first(const double *previous, const double *current, const R *body_point,
		const CrossingGround &ground, R minimum_relief, R horizontal_bound, R vertical_bound, R stop, int64_t &remaining,
		R window) {
	static const LakeTerrain kNoLake;
	const SurfaceTable &surfaces = *ground.surfaces;
	const LakeTerrain &lake = *ground.lake;
	const course::TrackT<R> &track = ground.track->geometry;
	if (--remaining < 0) return {};
	{
		const std::array<R, 3> point = crossing_point(crossing_pose(previous, current, 0.0), body_point);
		const R up = -point[2];
		const R relief = course::sample_track(track, point[0], point[1]).height;
		const R base = terrain_sample_validated(point[0], point[1], surfaces, lake)[0];
		if (up.v > 0.0 && relief.v >= minimum_relief.v && (relief + base).v > up.v) return {true, 0.0, 0.0};
	}
	// Sample's clipping planes, which bound the relief's support exactly.
	const R skirt = course::relief_skirt(track);
	const R east_limit = track.length + track.radius + track.lane_width * 0.5 + skirt;
	const R north_limit = track.center_north + track.radius + track.lane_width * 0.5 + skirt;
	const R north_floor = track.access_north_min - track.shoulder;
	R best = stop;
	R earliest_uncertain = kInf;
	std::array<std::array<R, 2>, kCrossingStack> stack;
	int depth_used = 0;
	stack[depth_used++] = {0.0, minf(1.0, stop)};
	while (depth_used > 0) {
		if (--remaining < 0) return {};
		const std::array<R, 2> interval = stack[--depth_used];
		const R low = interval[0];
		const R high = minf(interval[1], best);
		if (low.v >= best.v) continue;
		if (is_finite(best) && (best - low).v <= window.v) {
			earliest_uncertain = minf(earliest_uncertain, low);
			continue;
		}
		const R middle = low + (high - low) * 0.5;
		const std::array<R, 3> point = crossing_point(crossing_pose(previous, current, middle), body_point);
		const R up = -point[2];
		const R relief = course::sample_track(track, point[0], point[1]).height;
		const Vec3 dry = terrain_sample_validated(point[0], point[1], surfaces, kNoLake);
		const R dry_base = dry[0];
		const R base = lake.present ? terrain_sample_validated(point[0], point[1], surfaces, lake)[0] : dry_base;
		const R depth = relief + base - up;
		const R radius = horizontal_bound * (high - low) * 0.5;
		const R vertical_radius = vertical_bound * (high - low) * 0.5;
		const R error = kCrossingRounding * maxf(1.0, crossing_norm(point.data()) + radius);
		if ((absf(point[1] - track.center_east) - radius - error).v > east_limit.v ||
				(point[0] + radius + error).v < north_floor.v || (point[0] - radius - error).v > north_limit.v) {
			continue;
		}
		const R height_upper = course::height_upper_bound(track, point[0], point[1], radius + error) + error;
		if (!is_finite(depth + height_upper + radius)) return {};
		R base_upper = lake.present ? maxf(dry_base, 0.0) : dry_base;
		base_upper += ground.gradient * radius;
		if (lake.present) {
			const R edge = radius + error + kLakeEdgeEpsilon;
			if (lake_polygon_state(lake.shoreline, point[0], point[1]).v > edge.v &&
					!lake_outside_expanded_aabb(lake, point[0], point[1], kLakeSampleEpsilon) &&
					lake_polygon_state(lake.bank, point[0], point[1]).v > edge.v) {
				base_upper = -lake.water_level_down - minf(0.0, lake.profile_depth[0]);
			}
		}
		if (horizontal_bound.v == 0.0 && vertical_bound.v == 0.0 &&
				(depth.v <= 0.0 || relief.v < minimum_relief.v || up.v <= 0.0)) continue;
		if (height_upper.v < minimum_relief.v || (up + vertical_radius + error).v <= 0.0 ||
				(height_upper + base_upper - up + vertical_radius + error).v <= 0.0) continue;
		if (depth.v > 0.0 && relief.v >= minimum_relief.v && up.v > 0.0) best = middle;
		if ((high - low).v <= kCrossingLeafWidth || middle.v == low.v || middle.v == high.v) {
			earliest_uncertain = minf(earliest_uncertain, low);
			continue;
		}
		if (depth_used + 2 > kCrossingStack) return {}; // unreachable: 40 halvings reach a leaf
		if (best.v > middle.v) stack[depth_used++] = {middle, high};
		stack[depth_used++] = {low, middle};
	}
	const bool uncertain = earliest_uncertain.v < kInf;
	if (uncertain && (!is_finite(best) || (best - earliest_uncertain).v > window.v)) return {};
	return {true, best, uncertain ? maxf(0.0, best - earliest_uncertain) : R(0.0)};
}

// RcTrackCrossing.first with its hull proof. `prove` false always searches, as hull_proof_enabled = false does.
inline CrossingResult rc_track_first(const double *previous, const double *current, const double *hull, int64_t hull_size,
		const CrossingGround &ground, R minimum_relief, int64_t budget, bool prove) {
	const CrossingResult none{true, kInf, -1, 0.0};
	if (hull_size == 0) return none;
	if (hull_size % 3 != 0 || budget <= 0 || !is_finite(minimum_relief) || minimum_relief.v < 0.0) return {};
	for (int64_t i = 0; i < hull_size; ++i) {
		if (!std::isfinite(hull[i])) return {};
	}
	if (!crossing_state_valid(previous) || !crossing_state_valid(current)) return {};
	R qa[4], qb[4];
	R dot = 0.0, norm_a = 0.0, norm_b = 0.0;
	for (int axis = 0; axis < 4; ++axis) {
		qa[axis] = previous[6 + axis];
		qb[axis] = current[6 + axis];
		dot += qa[axis] * qb[axis];
		norm_a += qa[axis] * qa[axis];
		norm_b += qb[axis] * qb[axis];
	}
	if (dot.v < 0.0) {
		for (R &value : qb) value = -value;
	}
	R difference_squared = 0.0;
	for (int axis = 0; axis < 4; ++axis) difference_squared += (qb[axis] - qa[axis]) * (qb[axis] - qa[axis]);
	const R minimum_norm = sqrt_(minf(norm_a, norm_b) * 0.5) * (R(1.0) - kCrossingRounding);
	if (minimum_norm.v <= 0.0 || !is_finite(minimum_norm)) return {};
	const R angular_bound = 2.0 * sqrt_(difference_squared) / minimum_norm;
	const std::array<R, 3> translation = {R(current[0]) - previous[0], R(current[1]) - previous[1],
		R(current[2]) - previous[2]};
	const R horizontal_translation = sqrt_(translation[0] * translation[0] + translation[1] * translation[1]);
	const R vertical_translation = absf(translation[2]);
	if (!is_finite(angular_bound + horizontal_translation + vertical_translation + ground.gradient)) return {};
	if (prove && crossing_hull_clear(crossing_pose(previous, current, 0.0), translation, hull, hull_size, ground,
			minimum_relief, angular_bound, horizontal_translation, vertical_translation)) {
		return none;
	}
	for (const bool resolved : {false, true}) {
		CrossingResult best = none;
		R lower_bound = kInf;
		int64_t remaining = budget;
		bool refused = false;
		for (int64_t index = 0; index < hull_size / 3; ++index) {
			const R point[3] = {hull[3 * index], hull[3 * index + 1], hull[3 * index + 2]};
			const R norm = crossing_norm(point);
			const R horizontal_bound = horizontal_translation + angular_bound * norm;
			const R vertical_bound = vertical_translation + angular_bound * norm;
			R window = kCrossingFractionTolerance;
			if (resolved) {
				const R travel = horizontal_bound + vertical_bound;
				window = travel.v <= 0.0 ? R(kInf) : maxf(kCrossingFractionTolerance, kCrossingPoseResolution / travel);
			}
			const CrossingPoint found = crossing_point_first(previous, current, point, ground, minimum_relief,
				horizontal_bound, vertical_bound, best.fraction, remaining, window);
			if (!found.ok) {
				refused = true;
				break;
			}
			lower_bound = minf(lower_bound, found.fraction - found.uncertainty);
			if (found.fraction.v < best.fraction.v) best = {true, found.fraction, index, found.uncertainty};
		}
		if (refused) continue;
		if (best.index >= 0) best.uncertainty = maxf(0.0, best.fraction - lower_bound);
		return best;
	}
	return {};
}

// FlightSession._rc_track_hit's whole-tick gates: true when the tick stays above the course's height bound or outside
// its footprint, padded by the hull radius.
inline bool rc_track_out_of_reach(const double *previous, const double *candidate, const double *hull, int64_t hull_size,
		const CrossingGround &ground) {
	R reach = 0.0;
	for (int64_t at = 0; at < hull_size; at += 3) {
		const R point[3] = {hull[at], hull[at + 1], hull[at + 2]};
		reach = maxf(reach, crossing_norm(point));
	}
	const R bound = ground.track->max_height + max_height_validated(*ground.surfaces) + reach;
	if (minf(-R(previous[2]), -R(candidate[2])).v > bound.v) return true;
	const std::array<R, 4> &b = ground.track->bounds;
	return maxf(previous[0], candidate[0]).v < (b[0] - reach).v || minf(previous[0], candidate[0]).v > (b[1] + reach).v ||
		maxf(previous[1], candidate[1]).v < (b[2] - reach).v || minf(previous[1], candidate[1]).v > (b[3] + reach).v;
}

} // namespace nk
