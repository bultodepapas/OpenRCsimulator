// TPD-11: the toy parachutes' law (app/accessories/parachute/toy_parachute.gd), operation by operation in its order.
// Free of Godot types; nk_toy_drop_binding.cpp owns the call boundary. Read the reference for the reasons behind it.
#pragma once

#include <algorithm>
#include <array>
#include <cstdint>
#include <cstring>
#include <unordered_map>
#include <utility>
#include <vector>

#include "nk_rc_track.hpp"
#include "nk_spatial_weather.hpp"

namespace nk::toy {

constexpr int64_t kRevision = 3;
constexpr int64_t kMagic = 0x31445054;
constexpr double kH = 1.0 / 240.0;
constexpr int64_t kTickLimit = int64_t(1) << 51;
constexpr int kMaxToys = 12;
constexpr double kSizes[] = {0.25, 0.35, 0.55, 0.80, 1.10, 1.50};
constexpr double kReach = 100000.0;

constexpr double kMass = 0.050, kPackedCda = 0.002, kOpenCd = 1.2, kGravity = 9.80665, kProbe = 0.035;
constexpr int64_t kOpenTicks = 48, kStagger = 60, kCloseTicks = 48, kPackedTicks = 36, kInflateTicks = 144,
		kCollapseTicks = 96;
constexpr double kPart = 0.02;
constexpr int kMaxParts = 32, kBisections = 12;

constexpr double kCatchFill = 0.3, kSinkMin = 0.3, kSinkRange = 0.5;
constexpr int64_t kSinkTicks = 120, kSlipOneIn = 4, kSlipMinTicks = 720, kSlipRangeTicks = 1680;
constexpr double kRestNormalUp = 0.8, kRoofSlide = 0.7, kWallSlide = 1.2, kSlideLeave = 0.03;
constexpr double kDriftShare = 0.06, kDriftMax = 0.3, kDriftStep = 1.0;
constexpr int kDriftSteps = 60;
constexpr double kPodMass = 0.060, kPodCda = 0.0017, kHatchCda = 0.0010, kLoadAccelLimit = 98.0665;

enum State : int64_t { STOWED, AIR, GROUND, TREE, REST, WATER, SLIDE, LOST };
enum Surface : int64_t { S_NONE, S_GROUND, S_WATER, S_TREE, S_ROOF, S_VEHICLE, S_OBJECT };
enum Solid { BOX, CAPSULE, CROWN, ROOF };
enum Flag : int64_t { THROUGH_TREES = 1, REFILLING = 2 };
enum Event { E_CONTACT = 1, E_OPENED = 2, E_LOST = 4, E_SLIPPED = 8 };

constexpr int kSolidStride = 12;
constexpr double kCell = 8.0, kMaxSolidReach = 1000.0;
constexpr std::size_t kHead = 10, kReal = std::size_t(kMaxToys) + 4, kSlotInts = 9, kSlotReals = 18;
constexpr std::size_t kHeaderBytes = (kHead + kReal) * 8, kSlotBytes = (kSlotInts + kSlotReals) * 8;
constexpr int kPoseHead = 8, kPoseStride = 28;

struct Air {
	WeatherModel uniform; // sampled without its turbulence, which this law adds from the finished interval
	SpatialWeather spatial;
	bool is_spatial = false;
	bool turbulent = false;
};

struct Config {
	int64_t start_tick = 0;
	std::vector<double> diameters;
	bool release_all = false, carried = false;
	double pod_scale = 1.0;
	SurfaceTable surfaces;
	LakeTerrain lake;
	RcTrackRef track;
	std::vector<double> solids;
	Air air;
};

struct Slot {
	int64_t state = AIR, separated = 0, from = 0, hit = -1, cloth = -1, slip = -1, surface = S_NONE, solid = -1, flags = 0;
	R fraction = 0.0, fill = 0.0;
	Vec3 position{}, velocity{}, flow{}, normal{};
	std::array<R, 4> extra{};
};

inline bool all_finite(const double *values, std::size_t count) {
	for (std::size_t i = 0; i < count; ++i) {
		if (!std::isfinite(values[i])) return false;
	}
	return true;
}

inline bool all_finite(const Vec3 &v) { return is_finite(v[0]) && is_finite(v[1]) && is_finite(v[2]); }

inline bool within_reach(const double *values, std::size_t count) {
	for (std::size_t i = 0; i < count; ++i) {
		if (!(std::fabs(values[i]) <= kReach)) return false;
	}
	return true;
}

class Drop {
	struct Hit {
		bool ok = false;
		R fraction = 0.0;
		int64_t solid = -1, state = GROUND, surface = S_GROUND;
		Vec3 position{}, normal{};
	};
	struct Distance {
		R value;
		Vec3 normal;
	};
	enum class Step { same, moved, fault };

	std::vector<double> diameters_;
	bool release_all_ = false, carried_ = false;
	R pod_scale_ = 1.0;
	int64_t start_ = 0, tick_ = 0, request_ = -1, first_ = 0, cancel_ = -1;
	Vec3 load_velocity_{};
	bool load_known_ = false;
	std::array<Slot, kMaxToys> slots_{}, before_{};
	int64_t count_ = 0, before_count_ = 0;
	R door_before_ = 0.0;

	Air air_;
	SurfaceTable surfaces_;
	LakeTerrain lake_;
	RcTrackRef track_;
	R flat_top_ = 0.0, track_top_ = 0.0;
	std::vector<double> solids_;
	std::vector<std::array<R, 6>> boxes_;
	std::unordered_map<int64_t, std::vector<int32_t>> cells_;
	std::vector<uint8_t> gone_;
	mutable std::vector<int32_t> near_; // scratch of the current path

	int64_t size() const { return static_cast<int64_t>(diameters_.size()); }

	int64_t batch_size() const { return release_all_ ? size() - first_ : std::min<int64_t>(1, size() - first_); }

	int64_t close_start() const {
		return cancel_ >= 0 ? cancel_ : request_ + kOpenTicks + (batch_size() - 1) * kStagger;
	}

	R door() const {
		if (!busy()) return 0.0;
		const R opened = minf(1.0, R(double((cancel_ >= 0 ? cancel_ - 1 : tick_) - request_)) / double(kOpenTicks));
		return opened * (1.0 - R(double(std::max<int64_t>(0, tick_ - close_start()))) / double(kCloseTicks));
	}

	static R fill_at(R age_ticks) {
		const R x = clampf((age_ticks - double(kPackedTicks)) / double(kInflateTicks), 0.0, 1.0);
		return x * x * (3.0 - 2.0 * x);
	}

	struct AirSample {
		bool ok = false;
		R n = 0.0, e = 0.0, d = 0.0, density = 0.0;
	};

	AirSample air(const Vec3 &position, R time_s, const double *turbulence) const {
		const R at[3] = {position[0], position[1], minf(position[2], 0.0)};
		static const std::vector<R> no_aux;
		Vec3 wind = air_.is_spatial ? spatial_weather_wind(air_.spatial, at, time_s) :
				weather_wind(air_.uniform, at, time_s, no_aux, -1, kH);
		if (!all_finite(wind)) return {};
		if (air_.turbulent) {
			const R share = clampf((time_s - turbulence[6]) / kH, 0.0, 1.0);
			for (int axis = 0; axis < 3; ++axis) {
				wind[axis] += turbulence[axis] + share * (R(turbulence[3 + axis]) - turbulence[axis]);
			}
		}
		const R density = weather_air(air_.uniform, at[2]).density;
		if (!is_finite(density) || density <= 0.0) return {};
		return {true, wind[0], wind[1], wind[2], density};
	}

	Step fall(const Slot &slot, R diameter, int64_t at, const double *turbulence, Slot &next) const {
		const Vec3 &p = slot.position;
		const Vec3 &v = slot.velocity;
		const R half = kH * 0.5;
		const Vec3 mid = {p[0] + v[0] * half, p[1] + v[1] * half, p[2] + v[2] * half};
		const AirSample a = air(mid, (double(tick_) + 0.5) * R(kH), turbulence);
		next = slot;
		if (!a.ok) {
			next.state = LOST;
			next.hit = at;
			next.fill = fill_at(double(tick_ - slot.from));
			next.velocity = {0.0, 0.0, 0.0};
			return Step::moved;
		}
		const R fill = fill_at(R(double(tick_ - slot.from)) + 0.5);
#ifdef NK_MUTATION
		const R cda = kPackedCda + fill * (kOpenCd * kPi * (diameter * diameter) / 4.0 - kPackedCda); // negative control
#else
		const R cda = kPackedCda + fill * (R(kOpenCd) * kPi * diameter * diameter / 4.0 - kPackedCda);
#endif
		const R half_g = R(0.5) * kGravity * kH;
		const R n = v[0] - a.n;
		const R e = v[1] - a.e;
		const R d = v[2] + half_g - a.d;
		const R k = a.density * cda / (R(2.0) * kMass);
		const R divisor = 1.0 + k * sqrt_(n * n + e * e + d * d) * kH;
		const Vec3 velocity = {a.n + n / divisor, a.e + e / divisor, a.d + d / divisor + half_g};
		const Vec3 to = {p[0] + (v[0] + velocity[0]) * half, p[1] + (v[1] + velocity[1]) * half,
			p[2] + (v[2] + velocity[2]) * half};
		if (!all_finite(velocity) || !all_finite(to)) return Step::fault;
		next.position = to;
		next.velocity = velocity;
		next.flow = {a.n - velocity[0], a.e - velocity[1], a.d - velocity[2]};
		const bool catches = fill >= kCatchFill && !(slot.flags & THROUGH_TREES);
		const Hit hit = first_hit(p, to, catches, -1);
		if (!hit.ok) return Step::moved;
		next.fraction = hit.fraction;
		next.fill = fill_at(double(tick_ - slot.from) + hit.fraction);
		next.position = hit.position;
		next.flow = {a.n, a.e, a.d};
		next.velocity = {0.0, 0.0, 0.0};
		next.hit = at;
		next.cloth = at;
		next.surface = hit.surface;
		next.solid = hit.solid;
		next.normal = hit.normal;
		next.state = hit.state;
		return Step::moved;
	}

	static Slot let_go(const Slot &slot, int64_t at, const Vec3 &velocity, int64_t flag) {
		Slot next = slot;
		next.position = place(slot, at);
		next.velocity = velocity;
		next.state = AIR;
		next.from = at;
		next.slip = -1;
		next.solid = -1;
		next.surface = S_NONE;
		next.normal = {0.0, 0.0, -1.0};
		next.flags = slot.flags | flag | REFILLING;
		return next;
	}

	Slot slide(const Slot &slot, int64_t at) const {
		const Vec3 &p = slot.position;
		const auto &x = slot.extra;
		const R step = x[3] * kH;
		const Vec3 to = {p[0] + x[0] * step, p[1] + x[1] * step, p[2] + x[2] * step};
		const Hit hit = first_hit(p, to, false, slot.solid);
		Slot next = slot;
		if (hit.ok) {
			next.position = hit.position;
			next.hit = at;
			next.fraction = hit.fraction;
			next.surface = hit.surface;
			next.solid = hit.solid;
			next.normal = hit.normal;
			next.state = hit.state;
			return next;
		}
		next.position = to;
		if (distance(slot.solid, to).value > R(kProbe) + kSlideLeave) {
			return let_go(next, at, {x[0] * x[3], x[1] * x[3], x[2] * x[3]}, 0);
		}
		return next;
	}

	void settle(Slot &slot, int64_t index, int64_t at) const {
		const Vec3 &p = slot.position;
		if (slot.state == TREE) {
			const uint64_t dice = random(index, slot.separated);
			R sink = kSinkMin + kSinkRange * (R(double(dice & 0xffff)) / 65535.0);
			const Vec3 below = ground(p[0], p[1]);
			sink = clampf(-below[0] - kProbe - p[2], 0.0, sink);
			slot.extra = {sink, 0.0, 0.0, 0.0};
			if ((dice >> 16) % kSlipOneIn == 0) slot.slip = at + kSlipMinTicks + int64_t((dice >> 18) % kSlipRangeTicks);
		} else if (slot.state == WATER) {
			const R speed = sqrt_(slot.flow[0] * slot.flow[0] + slot.flow[1] * slot.flow[1]);
			const R drift = minf(kDriftMax, kDriftShare * speed);
			slot.extra = {0.0, 0.0, 0.0, 0.0};
			if (drift > 0.001) {
				const R north = slot.flow[0] / speed;
				const R east = slot.flow[1] / speed;
				R reach = 0.0;
				for (int step = 0; step < kDriftSteps; ++step) {
					const R ahead = reach + kDriftStep;
					if (!in_water(p[0] + north * ahead, p[1] + east * ahead)) break;
					reach = ahead;
				}
				slot.extra = {north * drift, east * drift, reach / drift, 0.0};
			}
		} else if (slot.state == SLIDE) {
			const Vec3 &normal = slot.normal;
			const R n = -normal[2] * normal[0];
			const R e = -normal[2] * normal[1];
			const R d = 1.0 - normal[2] * normal[2];
			const R length = sqrt_(n * n + e * e + d * d);
			if (normal[2] < -0.1 && length > 0.0) {
				slot.extra = {n / length, e / length, d / length, kRoofSlide};
			} else {
				slot.extra = {0.0, 0.0, 1.0, kWallSlide};
			}
		}
	}

	static Vec3 place(const Slot &slot, int64_t at) {
		const Vec3 &p = slot.position;
		if (slot.state == TREE) {
			const R x = clampf(R(double(at - slot.hit)) / double(kSinkTicks), 0.0, 1.0);
			return {p[0], p[1], p[2] + slot.extra[0] * (x * x * (3.0 - 2.0 * x))};
		}
		if (slot.state == WATER) {
			const R time = minf(R(double(at - slot.hit)) * kH, slot.extra[2]);
			return {p[0] + slot.extra[0] * time, p[1] + slot.extra[1] * time, p[2]};
		}
		return p;
	}

	static uint64_t random(int64_t index, int64_t separated) {
		uint64_t h = (uint64_t(index + 1) * 73856093u) ^ ((uint64_t(separated) & 0xffffffffu) * 19349663u);
		h &= 0xffffffffu;
		h ^= h >> 16;
		h = (h * 0x85ebca6bu) & 0xffffffffu;
		h ^= h >> 13;
		h = (h * 0xc2b2ae35u) & 0xffffffffu;
		return h ^ (h >> 16);
	}

	Vec3 ground(R north, R east) const { return ground_sample(north, east, surfaces_, lake_, track_).terrain; }

	// lake_surface.gd sample_covered_terrain_validated's signed shore distance, -1 outside its bounds.
	bool in_water(R north, R east) const {
		if (!lake_.present || !is_finite(north) || !is_finite(east) ||
				lake_outside_expanded_aabb(lake_, north, east, kLakeSampleEpsilon)) return false;
		const R shore = lake_polygon_state(lake_.shoreline, north, east);
		return (shore >= 0.0 && lake_polygon_state(lake_.bank, north, east) >= 0.0 ? absf(shore) : -absf(shore)) >= 0.0;
	}

	R ground_top(const Vec3 &from, const Vec3 &to) const {
		if (!track_) return flat_top_;
		const auto &b = track_->bounds;
		return maxf(from[0], to[0]) < b[0] || minf(from[0], to[0]) > b[1] || maxf(from[1], to[1]) < b[2] ||
						minf(from[1], to[1]) > b[3] ? flat_top_ : track_top_;
	}

	Hit first_hit(const Vec3 &from, const Vec3 &to, bool catches, int64_t skip) const {
		const bool low = maxf(from[2], to[2]) + kProbe >= -ground_top(from, to);
		find_near(from, to, catches, skip);
		if (!low && near_.empty()) return {};
		const R dn = to[0] - from[0];
		const R de = to[1] - from[1];
		const R dd = to[2] - from[2];
		if (low && touches_ground(from)) return hit_at(from, 0.0, low);
		const double wanted = std::ceil((sqrt_(dn * dn + de * de + dd * dd) / kPart).v);
		const int parts = wanted < 1.0 ? 1 : wanted > kMaxParts ? kMaxParts : int(wanted);
		const auto along = [&](R f) -> Vec3 { return {from[0] + dn * f, from[1] + de * f, from[2] + dd * f}; };
		for (int part = 1; part <= parts; ++part) {
			R high = R(double(part)) / double(parts);
			if (!touches(along(high), low)) continue;
			R free = R(double(part - 1)) / double(parts);
			for (int pass = 0; pass < kBisections; ++pass) {
				const R middle = 0.5 * (free + high);
				if (touches(along(middle), low)) high = middle;
				else free = middle;
			}
			return hit_at(along(high), high, low);
		}
		return {};
	}

	bool touches(const Vec3 &p, bool low) const {
		if (low && touches_ground(p)) return true;
		for (const int32_t index : near_) {
			if (distance(index, p).value <= kProbe) return true;
		}
		return false;
	}

	R support(const Vec3 &p, const Vec3 &below) const {
		if (lake_.present && below[0] < -lake_.water_level_down && in_water(p[0], p[1])) return -lake_.water_level_down;
		return below[0];
	}

	bool touches_ground(const Vec3 &p) const { return p[2] + kProbe >= -support(p, ground(p[0], p[1])); }

	Hit hit_at(const Vec3 &p, R fraction, bool low) const {
		Hit out;
		out.ok = true;
		out.fraction = fraction;
		if (low) {
			const Vec3 below = ground(p[0], p[1]);
			const R height = support(p, below);
			if (p[2] + kProbe >= -height) {
				const bool wet = height != below[0];
				const R length = sqrt_(1.0 + below[1] * below[1] + below[2] * below[2]);
				out.state = wet ? WATER : GROUND;
				out.surface = wet ? S_WATER : S_GROUND;
				out.position = {p[0], p[1], -height - kProbe};
				out.normal = wet ? Vec3{0.0, 0.0, -1.0} : Vec3{-below[1] / length, -below[2] / length, -1.0 / length};
				return out;
			}
		}
		R least = kInf;
		for (const int32_t index : near_) {
			const Distance found = distance(index, p);
			if (found.value < least) {
				least = found.value;
				out.solid = index;
				out.normal = found.normal;
			}
		}
		out.surface = out.solid < 0 ? int64_t(S_OBJECT) : surface_of(out.solid);
		out.state = out.surface == S_TREE ? TREE : out.normal[2] <= -kRestNormalUp ? REST : SLIDE;
		out.position = p;
		return out;
	}

	int64_t surface_of(int64_t index) const { return int64_t(solids_[index * kSolidStride + 11]); }

	void find_near(const Vec3 &from, const Vec3 &to, bool catches, int64_t skip) const {
		near_.clear();
		if (cells_.empty()) return;
		Vec3 lo, hi;
		for (int axis = 0; axis < 3; ++axis) {
			lo[axis] = minf(from[axis], to[axis]) - kProbe;
			hi[axis] = maxf(from[axis], to[axis]) + kProbe;
		}
		const int64_t north_end = cell(hi[0]), east_begin = cell(lo[1]), east_end = cell(hi[1]);
		for (int64_t north = cell(lo[0]); north <= north_end; ++north) {
			for (int64_t east = east_begin; east <= east_end; ++east) {
				const auto found = cells_.find(key(north, east));
				if (found == cells_.end()) continue;
				for (const int32_t index : found->second) {
					const auto &b = boxes_[index];
					if (index == skip || gone_[index] || b[0] > hi[0] || b[1] < lo[0] || b[2] > hi[1] || b[3] < lo[1] ||
							b[4] > hi[2] || b[5] < lo[2] || std::find(near_.begin(), near_.end(), index) != near_.end()) continue;
					const bool leaves = surface_of(index) == S_TREE;
					if (leaves ? !catches : distance(index, from).value <= kProbe) continue;
					near_.push_back(index);
				}
			}
		}
		std::sort(near_.begin(), near_.end());
	}

	static int64_t cell(R x) { return int64_t(std::floor((x / kCell).v)); }
	static int64_t key(int64_t north, int64_t east) { return (north + 32768) * 65536 + east + 32768; }

	Distance distance(int64_t index, const Vec3 &p) const {
		const double *solid = solids_.data() + index * kSolidStride;
		const R dn = p[0] - solid[1];
		const R de = p[1] - solid[2];
		const R up = solid[3] - p[2];
		const R hx = solid[4], hy = solid[5], hz = solid[6];
		const int type = int(solid[0]);
		if (type == CAPSULE) {
			const R over = up - clampf(up, -hy, hy);
			const R length = sqrt_(dn * dn + de * de + over * over);
			if (length <= 1.0e-9) return {-hz, {0.0, 0.0, -1.0}};
			return {length - hz, {dn / length, de / length, -over / length}};
		}
		const R s = solid[7], c = solid[8];
		const R x = -s * dn + c * de;
		const R z = -c * dn - s * de;
		if (type == CROWN) {
			const R wide = 1.0 - 0.25 * clampf(up / hy, -1.0, 1.0);
			const R q = sqrt_((x * x) / (hx * hx * wide) + (up * up) / (hy * hy) + (z * z) / (hz * hz * wide));
			return {(q - 1.0) * minf(hx, minf(hy, hz)) + kProbe, {0.0, 0.0, -1.0}};
		}
		const R ax = absf(x), az = absf(z);
		const R side = x >= 0.0 ? 1.0 : -1.0;
		const R front = z >= 0.0 ? 1.0 : -1.0;
		if (type == BOX) {
			const R gx = ax - hx;
			const R gy = absf(up) - hy;
			const R gz = az - hz;
			if (gy >= gx && gy >= gz) return {gy, {0.0, 0.0, up >= 0.0 ? -1.0 : 1.0}};
			if (gx >= gz) return {gx, {-s * side, c * side, 0.0}};
			return {gz, {-c * front, -s * front, 0.0}};
		}
		const R run_x = solid[9], run_z = solid[10];
		const R lx = sqrt_(hy * hy + run_x * run_x);
		const R lz = sqrt_(hy * hy + run_z * run_z);
		const R fx = (hy * ax + run_x * up - hy * hx) / lx;
		const R fz = (hy * az + run_z * up - hy * hz) / lz;
		if (-up >= fx && -up >= fz) return {-up, {0.0, 0.0, 1.0}};
		if (fx >= fz) return {fx, {-s * side * hy / lx, c * side * hy / lx, -run_x / lx}};
		return {fz, {-c * front * hy / lz, -s * front * hy / lz, -run_z / lz}};
	}

	bool index_solids(const std::vector<double> &solids) {
		solids_.clear();
		boxes_.clear();
		cells_.clear();
		gone_.clear();
		if (solids.size() % kSolidStride != 0 || solids.size() > std::size_t(kSolidStride) * 65536 ||
				!all_finite(solids.data(), solids.size())) return false;
		for (std::size_t at = 0; at < solids.size(); at += kSolidStride) {
			const double *solid = solids.data() + at;
			if (solid[0] != BOX && solid[0] != CAPSULE && solid[0] != CROWN && solid[0] != ROOF) return false;
			const int type = int(solid[0]);
			if (solid[4] < 0.0 || solid[5] < 0.0 || solid[6] <= 0.0 ||
					(type != CAPSULE && (solid[4] <= 0.0 || solid[5] <= 0.0)) || !(solid[11] >= double(S_TREE)) ||
					!(solid[11] < double(S_OBJECT) + 1.0) || solid[9] < 0.0 || solid[10] < 0.0 ||
					std::fabs(solid[1]) > kReach || std::fabs(solid[2]) > kReach) return false;
			const R hx = solid[4], hz = solid[6];
			R reach_n = hz, reach_e = hz;
			R top = R(solid[3]) - solid[5];
			R bottom = R(solid[3]) + solid[5];
			if (type == CAPSULE) {
				top -= hz;
				bottom += hz;
			} else {
				const R grow = type == CROWN ? 1.12 : 1.0;
				reach_n = (absf(solid[7]) * hx + absf(solid[8]) * hz) * grow;
				reach_e = (absf(solid[8]) * hx + absf(solid[7]) * hz) * grow;
				if (type == ROOF) bottom = solid[3];
			}
			if (reach_n > kMaxSolidReach || reach_e > kMaxSolidReach) return false;
			const std::array<R, 6> box = {R(solid[1]) - reach_n, R(solid[1]) + reach_n, R(solid[2]) - reach_e,
				R(solid[2]) + reach_e, top, bottom};
			boxes_.push_back(box);
			const int32_t index = int32_t(at / kSolidStride);
			for (int64_t north = cell(box[0]); north <= cell(box[1]); ++north) {
				for (int64_t east = cell(box[2]); east <= cell(box[3]); ++east) cells_[key(north, east)].push_back(index);
			}
		}
		solids_ = solids;
		gone_.assign(solids.size() / kSolidStride, 0);
		return true;
	}

	static R shown_fill(const Slot &slot, int64_t at) {
		return slot.state == AIR ? fill_at(double(at - slot.from)) : slot.fill;
	}

	static R shown_fold(const Slot &slot, int64_t at) {
		if (slot.state == AIR) {
			return slot.flags & REFILLING ? 1.0 - minf(1.0, R(double(at - slot.from)) / double(kPackedTicks)) : R(0.0);
		}
		return slot.cloth >= 0 ? minf(1.0, R(double(at - slot.cloth)) / double(kCollapseTicks)) : R(0.0);
	}

	int64_t mode_bits() const { return int64_t(release_all_) | (int64_t(carried_) << 1); }

	// Bytes are little endian on every supported platform, as the reference encodes them.
	template <typename T>
	static void write(uint8_t *&at, T value) {
		static_assert(sizeof(T) == 8);
		std::memcpy(at, &value, 8);
		at += 8;
	}
	template <typename T>
	static T read(const uint8_t *&at) {
		static_assert(sizeof(T) == 8);
		T value;
		std::memcpy(&value, at, 8);
		at += 8;
		return value;
	}

public:
	int64_t current_tick() const { return tick_; }
	int64_t remaining() const { return size() - count_; }
	bool busy() const { return request_ >= 0 && tick_ < close_start() + kCloseTicks; }

	int64_t next_due() const {
		if (request_ < 0 || cancel_ >= 0 || count_ - first_ >= batch_size()) return -1;
		return request_ + kOpenTicks + (count_ - first_) * kStagger;
	}

	const char *configure(Config &&config) {
		diameters_.clear();
		if (config.diameters.empty() || config.diameters.size() > std::size_t(kMaxToys)) return "one to twelve sizes are required";
		for (const double size : config.diameters) {
			if (std::find(std::begin(kSizes), std::end(kSizes), size) == std::end(kSizes)) return "unknown size";
		}
		if (config.start_tick < 0 || config.start_tick >= kTickLimit) return "invalid start tick";
		if (!(config.pod_scale >= 0.5 && config.pod_scale <= 5.0)) return "invalid pod scale";
		if (!surface_table_is_valid(config.surfaces.values)) return "invalid weather or ground";
		if (!index_solids(config.solids)) return "invalid collision shapes";
		air_ = std::move(config.air);
		air_.uniform.has_turbulence = false;
		surfaces_ = std::move(config.surfaces);
		lake_ = std::move(config.lake);
		track_ = std::move(config.track);
		flat_top_ = max_height_validated(surfaces_);
		track_top_ = flat_top_ + rc_track_max_height(track_);
		release_all_ = config.release_all;
		carried_ = config.carried;
		pod_scale_ = config.pod_scale;
		start_ = tick_ = config.start_tick;
		request_ = -1;
		first_ = 0;
		cancel_ = -1;
		load_velocity_ = {0.0, 0.0, 0.0};
		load_known_ = false;
		count_ = before_count_ = 0;
		door_before_ = 0.0;
		diameters_ = std::move(config.diameters);
		return "";
	}

	bool press(int64_t at) {
		if (at != tick_ || busy() || remaining() == 0) return false;
		request_ = at;
		first_ = count_;
		cancel_ = -1;
		return true;
	}

	int release(int64_t at, const double *outlet, std::size_t outlet_size, bool clear) {
		if (at != tick_ || next_due() != at || outlet_size != 6 || !within_reach(outlet, 6)) return -1;
		if (!clear) {
			cancel_ = at;
			return 0;
		}
		Slot slot;
		slot.separated = slot.from = at;
		slot.position = {outlet[0], outlet[1], outlet[2]};
		slot.velocity = {outlet[3], outlet[4], outlet[5]};
		slot.flow = {-outlet[3], -outlet[4], -outlet[5]};
		slot.normal = {0.0, 0.0, -1.0};
		slots_[count_++] = slot;
		return 1;
	}

	int advance(int64_t at, const double *turbulence, std::size_t turbulence_size) {
		if (diameters_.empty() || at != tick_ + 1 || at >= kTickLimit) return -1;
		if (air_.turbulent && (turbulence_size != 7 || !all_finite(turbulence, 7))) return -1;
		std::copy_n(slots_.begin(), count_, before_.begin());
		before_count_ = count_;
		door_before_ = door();
		std::array<Slot, kMaxToys> next = slots_;
		int events = 0;
		for (int64_t i = 0; i < count_; ++i) {
			const Slot &slot = slots_[i];
			Slot &moved = next[i];
			Step step = Step::same;
			if (slot.solid >= 0 && gone_[slot.solid] && (slot.state == TREE || slot.state == REST || slot.state == SLIDE)) {
				moved = let_go(slot, at, {0.0, 0.0, 0.0}, 0);
				step = Step::moved;
				events |= E_SLIPPED;
			} else if (slot.state == AIR) {
				step = fall(slot, diameters_[i], at, turbulence, moved);
			} else if (slot.state == SLIDE) {
				moved = slide(slot, at);
				step = Step::moved;
			} else if (slot.state == TREE && slot.slip == at) {
				moved = let_go(slot, at, {0.0, 0.0, 0.0}, THROUGH_TREES);
				step = Step::moved;
				events |= E_SLIPPED;
			}
			if (step == Step::fault) {
				tick_ = at;
				return -1;
			}
			if (step == Step::same) continue;
			if (moved.hit == at && moved.state != AIR && moved.state != LOST) {
				settle(moved, i, at);
				events |= E_CONTACT;
			}
			if (moved.state == LOST && slot.state != LOST) events |= E_LOST;
			if (moved.state == AIR && at - moved.from == kPackedTicks + kInflateTicks) events |= E_OPENED;
		}
		slots_ = next;
		tick_ = at;
		return events;
	}

	void set_gone(const int32_t *indices, std::size_t count) {
		std::fill(gone_.begin(), gone_.end(), 0);
		for (std::size_t i = 0; i < count; ++i) {
			if (indices[i] >= 0 && std::size_t(indices[i]) < gone_.size()) gone_[indices[i]] = 1;
		}
	}

	// false is the reference's empty result.
	bool carried_load(int64_t at, const double *seat, std::size_t seat_size, const double *turbulence,
			std::size_t turbulence_size, Vec3 &force) {
		force = {0.0, 0.0, 0.0};
		if (!carried_) return true;
		if (at != tick_ || seat_size != 6 || !all_finite(seat, 6) ||
				(air_.turbulent && (turbulence_size != 7 || !all_finite(turbulence, 7)))) return false;
		const AirSample a = air({seat[0], seat[1], seat[2]}, R(double(at)) * kH, turbulence);
		const Vec3 velocity = {seat[3], seat[4], seat[5]};
		Vec3 pull = {0.0, 0.0, 0.0};
		if (load_known_) {
			for (int axis = 0; axis < 3; ++axis) pull[axis] = (velocity[axis] - load_velocity_[axis]) / kH;
			const R size = sqrt_(pull[0] * pull[0] + pull[1] * pull[1] + pull[2] * pull[2]);
			if (size > kLoadAccelLimit) {
				for (int axis = 0; axis < 3; ++axis) pull[axis] *= kLoadAccelLimit / size;
			}
		}
		load_velocity_ = velocity;
		load_known_ = true;
		const R mass = kPodMass + R(kMass) * double(remaining());
		force = {-mass * pull[0], -mass * pull[1], mass * (kGravity - pull[2])};
		if (a.ok) {
			const R n = a.n - velocity[0];
			const R e = a.e - velocity[1];
			const R d = a.d - velocity[2];
			const R area = (kPodCda + kHatchCda * door()) * pod_scale_ * pod_scale_;
			const R push = 0.5 * a.density * area * sqrt_(n * n + e * e + d * d);
			force = {force[0] + push * n, force[1] + push * e, force[2] + push * d};
		}
		return all_finite(force);
	}

	double carried_mass() const { return carried_ ? (kPodMass + R(kMass) * double(remaining())).v : 0.0; }

	std::size_t poses_size() const { return kPoseHead + kPoseStride * diameters_.size(); }

	// `out` holds poses_size() values.
	void poses(double *out) const {
		std::fill_n(out, poses_size(), 0.0);
		out[0] = double(tick_);
		out[1] = door_before_;
		out[2] = door();
		out[3] = double(remaining());
		out[4] = double(size());
		out[5] = busy() ? 1.0 : 0.0;
		out[6] = double(next_due());
		out[7] = cancel_ >= 0 ? 1.0 : 0.0;
		for (int64_t i = 0; i < count_; ++i) {
			const Slot &now = slots_[i];
			const Slot &old = i < before_count_ ? before_[i] : now;
			const int64_t was = i < before_count_ ? tick_ - 1 : tick_;
			double *row = out + kPoseHead + kPoseStride * i;
			row[0] = double(now.state);
			row[1] = double(now.separated);
			row[2] = double(now.hit);
			row[3] = double(now.surface);
			row[4] = double(now.flags);
			row[5] = R(double(was - old.separated)) * kH;
			row[6] = R(double(tick_ - now.separated)) * kH;
			row[7] = shown_fill(old, was);
			row[8] = shown_fill(now, tick_);
			row[9] = shown_fold(old, was);
			row[10] = shown_fold(now, tick_);
			const Vec3 a = place(old, was), b = place(now, tick_);
			for (int axis = 0; axis < 3; ++axis) {
				row[11 + axis] = a[axis];
				row[14 + axis] = b[axis];
				row[17 + axis] = old.flow[axis];
				row[20 + axis] = now.flow[axis];
				row[23 + axis] = now.normal[axis];
			}
			row[26] = old.state == AIR ? 0.0 : (R(double(was - old.hit)) * kH).v;
			row[27] = now.state == AIR ? 0.0 : (R(double(tick_ - now.hit)) * kH).v;
		}
	}

	std::size_t snapshot_size() const { return kHeaderBytes + kSlotBytes * std::size_t(count_); }

	void snapshot(uint8_t *out) const {
		for (const int64_t value : {kMagic, kRevision, tick_, start_, request_, first_, cancel_, count_, size(), mode_bits()}) {
			write(out, value);
		}
		for (int i = 0; i < kMaxToys; ++i) write(out, i < size() ? diameters_[i] : 0.0);
		for (const R value : load_velocity_) write(out, value.v);
		write(out, load_known_ ? 1.0 : 0.0);
		for (int64_t i = 0; i < count_; ++i) {
			const Slot &slot = slots_[i];
			for (const int64_t value : {slot.state, slot.separated, slot.from, slot.hit, slot.cloth, slot.slip, slot.surface,
						slot.solid, slot.flags}) write(out, value);
			write(out, slot.fraction.v);
			write(out, slot.fill.v);
			for (const Vec3 *vector : {&slot.position, &slot.velocity, &slot.flow, &slot.normal}) {
				for (const R value : *vector) write(out, value.v);
			}
			for (const R value : slot.extra) write(out, value.v);
		}
	}

	bool restore(const uint8_t *in, std::size_t bytes) {
		if (diameters_.empty() || bytes < kHeaderBytes || (bytes - kHeaderBytes) % kSlotBytes != 0) return false;
		const std::size_t released = (bytes - kHeaderBytes) / kSlotBytes;
		if (released > diameters_.size()) return false;
		const int64_t count = int64_t(released);
		std::array<int64_t, kHead> head;
		for (int64_t &value : head) value = read<int64_t>(in);
		if (head[0] != kMagic || head[1] != kRevision || head[7] != count || head[8] != size() || head[9] != mode_bits() ||
				head[2] < 0 || head[2] >= kTickLimit || head[3] < 0 || head[3] > head[2] || head[4] < -1 || head[4] > head[2] ||
				head[5] < 0 || head[5] > count || head[6] < -1 || head[6] > head[2]) return false;
		std::array<double, kReal> reals;
		for (double &value : reals) value = read<double>(in);
		if (!all_finite(reals.data(), kReal)) return false;
		for (int i = 0; i < kMaxToys; ++i) {
			if (reals[i] != (i < size() ? diameters_[i] : 0.0)) return false;
		}
		std::array<Slot, kMaxToys> slots{};
		for (int64_t i = 0; i < count; ++i) {
			std::array<int64_t, kSlotInts> n;
			std::array<double, kSlotReals> r;
			for (int64_t &value : n) value = read<int64_t>(in);
			for (double &value : r) value = read<double>(in);
			if (!within_reach(r.data(), kSlotReals) || n[0] < AIR || n[0] > LOST || n[1] < head[3] || n[1] > head[2] ||
					n[2] < n[1] || n[2] > head[2] || n[3] > head[2] || n[4] > n[3] || n[6] < 0 || n[6] > S_OBJECT || n[7] < -1 ||
					n[7] >= int64_t(gone_.size()) || n[8] < 0 || n[8] > 3 || (n[0] != AIR && n[3] < 0) ||
					(n[0] == SLIDE && n[7] < 0)) return false;
			Slot &slot = slots[i];
			slot = {n[0], n[1], n[2], n[3], n[4], n[5], n[6], n[7], n[8], r[0], r[1], {r[2], r[3], r[4]}, {r[5], r[6], r[7]},
				{r[8], r[9], r[10]}, {r[11], r[12], r[13]}, {r[14], r[15], r[16], r[17]}};
		}
		tick_ = head[2];
		start_ = head[3];
		request_ = head[4];
		first_ = head[5];
		cancel_ = head[6];
		load_velocity_ = {reals[kMaxToys], reals[kMaxToys + 1], reals[kMaxToys + 2]};
		load_known_ = reals[kMaxToys + 3] != 0.0;
		slots_ = before_ = slots;
		count_ = before_count_ = count;
		door_before_ = door();
		return true;
	}
};

} // namespace nk::toy
