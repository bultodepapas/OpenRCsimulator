// NK-15c: the RC car circuit under aircraft (app/physics/ground_vehicle/airfield_track.gd), for every ground law of the
// kernel. The course itself is the ground vehicles' header, evaluated with the left-first scalar; there is no second
// formula. The binding decodes the course once (nk_rc_track_binding.hpp); a stage call only reads prepared scalars.
#pragma once

#include <array>
#include <memory>

#include "nk_terrain.hpp"

namespace nk {

// The scalar hooks of airfield_geometry.hpp, found by argument-dependent lookup. They precede its templates' use.
inline R geometry_abs(R x) { return absf(x); }
inline R geometry_sqrt(R x) { return sqrt_(x); }

} // namespace nk

#include "../../rc-monster-truck/native/src/airfield_geometry.hpp"

namespace nk {

namespace course = openrc::airfield_geometry;

struct RcTrack {
	course::TrackT<R> geometry;
	R max_height = 0.0; // AirfieldTrack.max_height_m
	std::array<R, 4> bounds{}; // AirfieldTrack.bounds_ne
	R mu_factor = 1.0, rolling_factor = 1.0; // AirfieldTrack.surface_factors
};

// Shared and immutable: the posed ground of a retractable gear and the prepared stage hold one course.
using RcTrackRef = std::shared_ptr<const RcTrack>;

// A field terrain sample with the course added (AirfieldTrack.composed) and its dirt coverage. Without a course the
// sample passes through untouched, so every flight without one keeps its exact bits.
struct GroundSample {
	Vec3 terrain{};
	R coverage = 0.0;
};

inline GroundSample rc_track_composed(const Vec3 &terrain, const RcTrackRef &track, R north, R east) {
	if (!track) return {terrain, 0.0};
	const course::OverlayT<R> overlay = course::sample_track(track->geometry, north, east);
	return {{terrain[0] + overlay.height, terrain[1] + overlay.dn, terrain[2] + overlay.de}, overlay.coverage};
}

inline GroundSample ground_sample(R north, R east, const SurfaceTable &surfaces, const LakeTerrain &lake,
		const RcTrackRef &track) {
	return rc_track_composed(terrain_sample_validated(north, east, surfaces, lake), track, north, east);
}

inline R rc_track_max_height(const RcTrackRef &track) { return track ? track->max_height : R(0.0); }

} // namespace nk
