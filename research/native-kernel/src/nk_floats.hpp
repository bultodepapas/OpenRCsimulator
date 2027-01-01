// FLP: calm-water loads of the stepped twin floats (app/physics/twin_floats.gd water_loads, app/physics/boat/model.gd
// hull_loads) with the pontoons' air drag and ground-effect datum (app/sim/floatplane_session.gd _ground_evaluation and
// _ground_up). Operation order follows the GDScript line by line. The reference keeps a disc of proven open water only
// to skip polygon walks; the answers are the same, so this port measures the shoreline at every stage.
#pragma once

#include <array>
#include <vector>

#include "nk_terrain.hpp"

namespace nk {

constexpr double kFloatRadius = 1.24;
constexpr double kFloatBladeEnd = 0.56;
constexpr double kFloatBladeArm = -0.91;
constexpr double kFloatBladeHeight = 0.09;
constexpr int kFloatCell = 6;

struct FloatModel {
	bool present = false;
	std::vector<double> cells; // x, y, bottom, deck, area, rise: body FRD about the installed datum
	std::vector<double> keels;
	std::array<R, 3> origin{};
	R half_track = 0.0;
};

// lake_surface.gd _contains, from the signed distance of the same edge walk.
inline bool lake_contains(const std::vector<double> &polygon, R north, R east) {
	return lake_polygon_state(polygon, north, east).v >= 0.0;
}

// lake_surface.gd _blend_fraction.
inline R lake_blend_fraction(const LakeTerrain &lake, R north, R east) {
	const R shore = lake_polygon_state(lake.shoreline, north, east);
	if (shore.v >= 0.0) return 1.0;
	const R bank = lake_polygon_state(lake.bank, north, east);
	if (!(bank.v >= 0.0)) return 0.0;
	const R shore_distance = absf(shore);
	const R bank_distance = absf(bank);
	const R span = shore_distance + bank_distance;
	return span.v <= 0.0 ? R(1.0) : lake_smoothstep(bank_distance / span);
}

// boat/model.gd hull_loads with no damage. `wet` selects the cells over water; nullptr takes them all.
inline void float_hull_loads(const R *s, const R *plane, const std::vector<double> &cells, const std::vector<char> *wet_cells,
		std::array<R, 6> &out) {
	const R u = s[3], v = s[4], w = s[5], p = s[10], q = s[11], r = s[12];
	const R dx = plane[4], dy = plane[5], dz = plane[6];
	R fx = 0.0, fy = 0.0, fz = 0.0, mx = 0.0, my = 0.0, mz = 0.0;
	const R lift_scale = R(499.0) * 0.37 * maxf(0.0, dz);
	const R resistance = R(2.0) * (R(1.0) + 0.0);
	R middle = 0.0, slope = 0.0, share = 4.0, sum = 0.0, first = 0.0, second = 0.0;
	const size_t size = cells.size();
	for (size_t i = 0; i < size; i += kFloatCell) {
		if (wet_cells != nullptr && !(*wet_cells)[i / kFloatCell]) continue;
		const R c0 = cells[i], c1 = cells[i + 1], c2 = cells[i + 2], c3 = cells[i + 3], c4 = cells[i + 4];
		const R h = plane[0] + c0 * plane[1] + c1 * plane[2];
		const R hb = h + c2 * plane[3];
		const R ht = h + c3 * plane[3];
		if (maxf(hb, ht).v <= 0.0) continue;
		R depth = c2 - c3;
		if (minf(hb, ht).v < 0.0) depth = maxf(hb, ht) / absf(plane[3]);
		const R wet = c4 * minf(1.0, depth / 0.012);
		sum += wet;
		first += wet * c0;
		second += wet * c0 * c0;
	}
	if (sum.v > 0.0) {
		middle = first / sum;
		const R spread = maxf(0.0, second / sum - middle * middle);
		slope = R(1.0) / sqrt_(R(12.0) * (spread + 0.0001));
		share = R(1.0) / (R(0.25) + spread * slope * slope);
	}
	for (size_t i = 0; i < size; i += kFloatCell) {
		if (wet_cells != nullptr && !(*wet_cells)[i / kFloatCell]) continue;
		const R x = cells[i], y = cells[i + 1], bottom = cells[i + 2], top = cells[i + 3], area = cells[i + 4], rise = cells[i + 5];
		const R h = plane[0] + x * plane[1] + y * plane[2];
		const R hb = h + bottom * plane[3];
		const R ht = h + top * plane[3];
		if (maxf(hb, ht).v <= 0.0) continue;
		R depth = bottom - top;
		if (minf(hb, ht).v < 0.0) depth = maxf(hb, ht) / absf(plane[3]);
		const R z = plane[3].v > 0.0 ? bottom - R(0.5) * depth : top + R(0.5) * depth;
		const R wet = area * minf(1.0, depth / 0.012);
		const R vx = u + q * z - r * y - dx * plane[7];
		const R vy = v + r * x - p * z - dy * plane[7];
		const R vz = w + p * y - q * x - dz * plane[7];
		const R heave = vx * dx + vy * dy + vz * dz;
		const R up = R(998.0) * 9.80665 * area * depth + wet * heave * (R(690.0) + R(260.0) * maxf(0.0, heave));
		const R shape = R(0.5) + (x - middle) * slope;
		const R pressure = share * shape * shape;
		R lift = 0.0;
		const R entry = vz + rise * vx;
		if (vx.v > 0.0 && entry.v > 0.0) lift = lift_scale * pressure * wet * vx * minf(entry, R(0.30) * vx);
		const R ax = -up * dx - wet * vx * (R(0.9) + resistance * absf(vx)) - lift * rise;
		const R ay = -up * dy - wet * vy * (R(95.0) + R(110.0) * pressure * absf(vx) + R(420.0) * absf(vy));
		const R az = -up * dz - lift;
		fx += ax;
		fy += ay;
		fz += az;
		mx += y * az - z * ay;
		my += z * ax - x * az;
		mz += x * ay - y * ax;
	}
	out = {fx, fy, fz, mx, my, mz};
}

// twin_floats.gd water_loads: false when no float touches the water.
inline bool float_water_loads(const R *s, const FloatModel &m, const LakeTerrain &lake, R rudder, std::array<R, 6> &loads,
		std::vector<char> &wet_cells) {
	if ((s[2] + kFloatRadius).v < lake.water_level_down.v) return false;
	const R inverse[4] = {s[6], -s[7], -s[8], -s[9]};
	const R world_down[3] = {0.0, 0.0, 1.0};
	const std::array<R, 3> down = q_rotate3(inverse, world_down);
	const R plane[8] = {s[2] - lake.water_level_down, down[0], down[1], down[2], down[0], down[1], down[2], 0.0};
	const R lowest = plane[0] + (absf(plane[1]) * 0.85 + absf(plane[2]) * 0.36 + absf(plane[3]) * 0.45);
	if (lowest.v < 0.0) return false;
	bool touched = false;
	for (size_t i = 0; i < m.keels.size() && !touched; i += 3) {
		const R depth = plane[0] + plane[1] * m.keels[i] + plane[2] * m.keels[i + 1] + plane[3] * m.keels[i + 2];
		touched = (depth + absf(plane[2]) * 0.056 + maxf(-plane[3], 0.0) * 0.15).v >= 0.0;
	}
	if (!touched) return false;
	const R shore = lake_polygon_state(lake.shoreline, s[0], s[1]);
	if (shore.v < -kFloatRadius) return false;
	const R att[4] = {s[6], s[7], s[8], s[9]};
	bool has_loads = false;
	loads = std::array<R, 6>{};
	if (shore.v > kFloatRadius) {
		float_hull_loads(s, plane, m.cells, nullptr, loads);
		has_loads = true;
	} else {
		wet_cells.assign(m.cells.size() / kFloatCell, 0);
		for (size_t i = 0; i < m.cells.size(); i += kFloatCell) {
			const R arm[3] = {m.cells[i], m.cells[i + 1], m.cells[i + 2]};
			const std::array<R, 3> offset = q_rotate3(att, arm);
			if (lake_contains(lake.shoreline, s[0] + offset[0], s[1] + offset[1])) {
				wet_cells[i / kFloatCell] = 1;
				has_loads = true;
			}
		}
		if (has_loads) float_hull_loads(s, plane, m.cells, &wet_cells, loads);
	}
	const R sn = sin_(rudder);
	const R cs = cos_(rudder);
	const R x = m.origin[0] + kFloatBladeArm;
	const R tip = m.origin[2] + kFloatBladeEnd;
	for (int side = 0; side < 2; ++side) {
		const R y = m.origin[1] + (side == 0 ? -m.half_track : m.half_track);
		const R bottom = plane[0] + plane[1] * x + plane[2] * y + plane[3] * tip;
		const R top = bottom - plane[3] * kFloatBladeHeight;
		if (maxf(bottom, top).v <= 0.0) continue;
		R wet = kFloatBladeHeight;
		if (minf(bottom, top).v < 0.0) wet = maxf(bottom, top) / absf(plane[3]);
		const R z = plane[3].v >= 0.0 ? tip - R(0.5) * wet : tip - kFloatBladeHeight + R(0.5) * wet;
		if (shore.v <= kFloatRadius) {
			const R arm[3] = {x, y, z};
			const std::array<R, 3> offset = q_rotate3(att, arm);
			if (!lake_contains(lake.shoreline, s[0] + offset[0], s[1] + offset[1])) continue;
		}
		has_loads = true;
		const R ax = s[3] + s[11] * z - s[12] * y;
		const R ay = s[4] + s[12] * x - s[10] * z;
		const R normal = ax * sn + ay * cs;
#ifdef NK_MUTATION
		const R force = R(-499.0) * wet * 0.045 * normal * sqrt_(R(2.0) * ax * ax + normal * normal); // negative control
#else
		const R force = R(-499.0) * wet * 0.045 * normal * sqrt_(normal * normal + R(2.0) * ax * ax);
#endif
		loads[0] += force * sn;
		loads[1] += force * cs;
		loads[3] -= z * force * cs;
		loads[4] += z * force * sn;
		loads[5] += force * (x * cs - y * sn);
	}
	return has_loads;
}

// floatplane_session.gd _ground_evaluation: pontoon and brace drag, then the water.
inline void float_loads(const R *s, const FloatModel &m, const LakeTerrain &lake, R rho, R rudder, std::array<R, 6> &out,
		std::vector<char> &wet_cells) {
	const R z = 0.31;
	const R u = s[3] + z * s[11];
	const R v = s[4] - z * s[10];
	const R scale = R(-0.5) * rho;
	const R fx = scale * 0.014 * absf(u) * u;
	const R fy = scale * 0.15 * absf(v) * v;
	out = {fx, fy, 0.0, -z * fy, z * fx, 0.0};
	std::array<R, 6> water{};
	if (float_water_loads(s, m, lake, rudder, water, wet_cells)) {
		for (int i = 0; i < 6; ++i) out[i] += water[i];
	}
}

} // namespace nk
